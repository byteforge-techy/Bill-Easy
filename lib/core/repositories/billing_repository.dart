// ─────────────────────────────────────────────────────────────────────────────
// lib/core/repositories/billing_repository.dart
//
// Phase 0 (repository extraction): all billing writes now go through here
// instead of being scattered raw-SQL in payment_screen.dart. Two behavior
// fixes bundled in with the extraction, both found while reading the old code:
//
//   1. Bill creation (insert bill -> insert bill_items -> deduct stock ->
//      update customer udhaar -> insert payment record) is now wrapped in a
//      single db.transaction(). Previously these were independent awaits; if
//      the app was killed mid-sequence you could end up with a bill row and
//      partial stock deduction, or a bill with no udhaar entry recorded.
//
//   2. Bill numbering no longer uses `SELECT COUNT(*) FROM bills`, which
//      reuses numbers after a delete and will collide across two offline
//      devices billing for the same shop once multi-device sync exists. It
//      now increments an atomic counter row (`app_counters`) inside the same
//      transaction as the bill insert.
//
// This repository is also the intended seam for the future Supabase outbox:
// once sync is added, it writes to `sync_outbox` from inside the same
// transaction, without any screen code needing to change.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:sqflite/sqflite.dart';
import '../database/db_helper.dart';
import 'ledger.dart';

class BillItemInput {
  final int productId;
  final String name;
  final String? hsnCode;
  final double qty;
  final String unit;
  final double sellingPrice;
  final double gstRate;
  final double gstAmount;
  final double total;

  BillItemInput({
    required this.productId,
    required this.name,
    this.hsnCode,
    required this.qty,
    required this.unit,
    required this.sellingPrice,
    required this.gstRate,
    required this.gstAmount,
    required this.total,
  });
}

class CreateBillResult {
  final int billId;
  final String billNumber;
  final String status; // 'paid' | 'partial' | 'unpaid'
  final double amountDue;

  CreateBillResult({
    required this.billId,
    required this.billNumber,
    required this.status,
    required this.amountDue,
  });
}

class BillingRepository {
  BillingRepository._internal();
  static final BillingRepository instance = BillingRepository._internal();

  /// Creates a bill, its line items, deducts stock, and (if there's an
  /// amount due) updates the customer's udhaar balance and records a
  /// payments ledger entry — all atomically.
  Future<CreateBillResult> createBill({
    required List<BillItemInput> items,
    required double subtotal,
    required double totalGst,
    required double discount,
    required double totalAmount,
    required String paymentMode,
    required double amountPaid,
    int? customerId,
    String? customerName,
    String? notes,
    // Phase 5: restaurant table/order billing. Null/'retail' for every
    // other vertical — no change to the insert shape otherwise.
    int? tableId,
    String orderType = 'retail',
  }) async {
    final db = await DbHelper.instance.db;
    final due = totalAmount - amountPaid;
    final status = amountPaid >= totalAmount
        ? 'paid'
        : amountPaid > 0
            ? 'partial'
            : 'unpaid';
    final now = DateTime.now().toIso8601String();

    late final int billId;
    late final String billNumber;

    await db.transaction((txn) async {
      billNumber = await _nextBillNumberTxn(txn);

      billId = await txn.insert('bills', {
        'bill_number': billNumber,
        'customer_id': customerId,
        'customer_name': customerName ?? 'Walk-in',
        'subtotal': subtotal,
        'total_gst': totalGst,
        'discount': discount,
        'total_amount': totalAmount,
        'payment_mode': paymentMode,
        'amount_paid': amountPaid,
        'amount_due': due > 0 ? due : 0,
        'status': status,
        'notes': notes,
        'table_id': tableId,
        'order_type': orderType,
        'created_at': now,
      });

      for (final item in items) {
        await txn.insert('bill_items', {
          'bill_id': billId,
          'product_id': item.productId,
          'product_name': item.name,
          'hsn_code': item.hsnCode,
          'quantity': item.qty,
          'unit': item.unit,
          'selling_price': item.sellingPrice,
          'gst_rate': item.gstRate,
          'gst_amount': item.gstAmount,
          'total': item.total,
        });

        await txn.rawUpdate(
          'UPDATE products SET stock = stock - ? WHERE id = ?',
          [item.qty, item.productId],
        );
      }

      if (customerId != null && due > 0) {
        await txn.insert('payments', {
          'customer_id': customerId,
          'bill_id': billId,
          'amount': due,
          'type': 'credit',
          'notes': 'Bill $billNumber',
          'created_at': now,
        });

        // total_due is derived from the ledger (never incremented blindly),
        // so the stored balance and the statement can't drift apart.
        await recomputeTotalDue(txn, customerId);
      }
    });

    return CreateBillResult(
      billId: billId,
      billNumber: billNumber,
      status: status,
      amountDue: due > 0 ? due : 0,
    );
  }

  /// Atomically increments and returns the next bill number, e.g. INV-0043.
  /// Must be called inside an existing transaction so the increment and the
  /// bill insert can't interleave with another in-flight bill creation.
  Future<String> _nextBillNumberTxn(Transaction txn) async {
    final rows = await txn.rawQuery(
      "SELECT value FROM app_counters WHERE key = 'bill_seq'",
    );
    final current = rows.isEmpty ? 0 : (rows.first['value'] as int? ?? 0);
    final next = current + 1;

    if (rows.isEmpty) {
      await txn.insert('app_counters', {'key': 'bill_seq', 'value': next});
    } else {
      await txn.rawUpdate(
        "UPDATE app_counters SET value = ? WHERE key = 'bill_seq'",
        [next],
      );
    }

    return 'INV-${next.toString().padLeft(4, '0')}';
  }

  /// Edits a bill's payment (amount paid + mode) and keeps the khata ledger in
  /// sync — atomically (bugs #1 and #3).
  ///
  /// The change in amount-paid is posted to the `payments` ledger as a signed
  /// event tagged with this bill:
  ///   • paid MORE than before → a 'payment' row for the extra received
  ///   • paid LESS than before → a 'credit' row (owes more again)
  /// Then total_due is re-derived from the ledger. Walk-in bills (no customer)
  /// touch no ledger — there's no account to post to.
  Future<void> editBillPayment({
    required int billId,
    required int? customerId,
    required double totalAmount,
    required double oldAmountPaid,
    required double newAmountPaid,
    required String paymentMode,
  }) async {
    final db = await DbHelper.instance.db;
    final now = DateTime.now().toIso8601String();

    final newPaid = newAmountPaid < 0
        ? 0.0
        : (newAmountPaid > totalAmount ? totalAmount : newAmountPaid);
    final newDue = totalAmount - newPaid;
    final status = newPaid >= totalAmount
        ? 'paid'
        : newPaid > 0
            ? 'partial'
            : 'unpaid';

    await db.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT bill_number FROM bills WHERE id = ?',
        [billId],
      );
      final billNo =
          rows.isNotEmpty ? (rows.first['bill_number']?.toString() ?? '') : '';

      await txn.update(
        'bills',
        {
          'payment_mode': paymentMode,
          'amount_paid': newPaid,
          'amount_due': newDue,
          'status': status,
        },
        where: 'id = ?',
        whereArgs: [billId],
      );

      if (customerId != null) {
        final delta = newPaid - oldAmountPaid; // + = more received
        if (delta > 0) {
          await txn.insert('payments', {
            'customer_id': customerId,
            'bill_id': billId,
            'amount': delta,
            'type': 'payment',
            'notes': 'Payment (edited $billNo)',
            'created_at': now,
          });
        } else if (delta < 0) {
          await txn.insert('payments', {
            'customer_id': customerId,
            'bill_id': billId,
            'amount': -delta,
            'type': 'credit',
            'notes': 'Adjustment (edited $billNo)',
            'created_at': now,
          });
        }
        await recomputeTotalDue(txn, customerId);
      }
    });
  }

  /// Deletes a bill and reverses everything it touched — atomically
  /// (bugs #2 and #3): restores stock, removes the bill's own ledger rows
  /// (its credit row + any edit adjustments tagged to it), deletes the line
  /// items and the bill, then re-derives total_due.
  ///
  /// Customer-level receipts (FIFO "record payment" rows, which carry no
  /// bill_id) are intentionally KEPT — that money was really received. If
  /// deleting the bill leaves the customer having paid more than they owe, the
  /// re-derived balance correctly becomes a negative figure (an advance),
  /// rather than being silently clamped to zero.
  Future<void> deleteBill({
    required int billId,
    required int? customerId,
  }) async {
    final db = await DbHelper.instance.db;

    await db.transaction((txn) async {
      final items = await txn.rawQuery(
        'SELECT product_id, quantity FROM bill_items WHERE bill_id = ?',
        [billId],
      );
      for (final it in items) {
        await txn.rawUpdate(
          'UPDATE products SET stock = stock + ? WHERE id = ?',
          [it['quantity'], it['product_id']],
        );
      }

      // Reverse only THIS bill's ledger rows (credit + edit adjustments).
      await txn.delete('payments', where: 'bill_id = ?', whereArgs: [billId]);
      await txn.delete('bill_items', where: 'bill_id = ?', whereArgs: [billId]);
      await txn.delete('bills', where: 'id = ?', whereArgs: [billId]);

      if (customerId != null) {
        await recomputeTotalDue(txn, customerId);
      }
    });
  }
}
