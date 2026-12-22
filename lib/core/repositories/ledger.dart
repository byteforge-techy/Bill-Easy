// ─────────────────────────────────────────────────────────────────────────────
// lib/core/repositories/ledger.dart
//
// Single source of truth for a customer's outstanding balance (khata).
//
// `customers.total_due` is now a DERIVED value, recomputed from the `payments`
// ledger after every mutation:
//
//     total_due = Σ(credit) − Σ(payment)
//
//   • 'credit'  rows = udhaar given (a bill taken on credit, or an upward
//                      adjustment when an edit increases what's owed)
//   • 'payment' rows = cash/UPI received (incl. downward edits)
//
// A NEGATIVE result means the customer is in CREDIT — they've paid an advance.
// We no longer clamp with MAX(0, …); clamping was hiding reconciliation errors
// (bug #4). Deriving the balance guarantees the customer-statement PDF and the
// stored total_due can never drift apart, because both read the same ledger.
//
// `DatabaseExecutor` is the shared supertype of `Database` and `Transaction`,
// so this helper works both standalone and inside an open transaction.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:sqflite/sqflite.dart';

/// Recomputes `customers.total_due` for [customerId] from the payments ledger
/// and writes it back. Returns the new balance (negative = advance/credit).
Future<double> recomputeTotalDue(DatabaseExecutor db, int customerId) async {
  final rows = await db.rawQuery(
    "SELECT COALESCE(SUM(CASE type "
    "WHEN 'credit'  THEN amount "
    "WHEN 'payment' THEN -amount "
    "ELSE 0 END), 0) AS due "
    "FROM payments WHERE customer_id = ?",
    [customerId],
  );
  final due = (rows.first['due'] as num?)?.toDouble() ?? 0;
  await db.update(
    'customers',
    {'total_due': due},
    where: 'id = ?',
    whereArgs: [customerId],
  );
  return due;
}
