// ─────────────────────────────────────────────────────────────────────────────
// lib/core/repositories/customer_repository.dart
//
// Phase 0 (repository extraction). recordPayment() had the same atomicity gap
// as the old bill-creation code: inserting the payment row, allocating it
// across open bills (a loop of updates), and updating customers.total_due
// were three+ independent awaits. Now wrapped in one db.transaction().
// ─────────────────────────────────────────────────────────────────────────────

import '../database/db_helper.dart';
import 'ledger.dart';

class CustomerRepository {
  CustomerRepository._internal();
  static final CustomerRepository instance = CustomerRepository._internal();

  /// Records a cash/payment receipt against a customer's udhaar, allocating
  /// it across their open bills oldest-first, and reduces total_due —
  /// atomically.
  Future<void> recordPayment({
    required int customerId,
    required double amount,
  }) async {
    final db = await DbHelper.instance.db;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      await txn.insert('payments', {
        'customer_id': customerId,
        'amount': amount,
        'type': 'payment',
        'notes': 'Cash received',
        'created_at': now,
      });

      double remaining = amount;
      final openBills = await txn.rawQuery(
        "SELECT id, total_amount, amount_paid, amount_due FROM bills "
        "WHERE customer_id = ? AND status != 'paid' ORDER BY created_at ASC",
        [customerId],
      );

      for (final bill in openBills) {
        if (remaining <= 0) break;
        final total = (bill['total_amount'] as num).toDouble();
        final paid = (bill['amount_paid'] as num?)?.toDouble() ?? 0;
        final due = (bill['amount_due'] as num?)?.toDouble() ?? (total - paid);
        if (due <= 0) continue;
        final applied = remaining >= due ? due : remaining;
        final newDue = due - applied;

        await txn.update(
          'bills',
          {
            'amount_paid': paid + applied,
            'amount_due': newDue,
            'status': newDue <= 0 ? 'paid' : 'partial',
          },
          where: 'id = ?',
          whereArgs: [bill['id']],
        );
        remaining -= applied;
      }

      // Re-derive total_due from the ledger instead of a clamped decrement.
      // If the payment exceeds what's owed, the balance correctly goes negative
      // (an advance) rather than being swallowed by MAX(0, …).
      await recomputeTotalDue(txn, customerId);
    });
  }

  Future<int> addCustomer({
    required String name,
    String? mobile,
    String? address,
    String? gstin,
  }) async {
    final db = await DbHelper.instance.db;
    return db.insert('customers', {
      'name': name,
      'mobile': mobile,
      'address': address,
      'gstin': gstin,
      'total_due': 0,
      'created_at': DateTime.now().toIso8601String(),
    });
  }
}
