// ─────────────────────────────────────────────────────────────────────────
// lib/core/repositories/table_repository.dart
// Phase 5, first pass at restaurant billing.
//
// Deliberately minimal: a table is either 'free' or 'occupied'. No table
// merging/splitting, no per-table running-order display (an occupied table
// with no bill yet vs one mid-order look the same), no KOT ticket printing.
// Those are documented follow-ups, not done here — see the Phase 5 PR
// description.
// ─────────────────────────────────────────────────────────────────────────

import '../database/db_helper.dart';

class TableRepository {
  TableRepository._internal();
  static final TableRepository instance = TableRepository._internal();

  Future<List<Map<String, dynamic>>> listTables() async {
    final db = await DbHelper.instance.db;
    return db.query('restaurant_tables', orderBy: 'name ASC');
  }

  Future<int> addTable({required String name, int? seats}) async {
    final db = await DbHelper.instance.db;
    return db.insert('restaurant_tables', {
      'name': name,
      'seats': seats,
      'status': 'free',
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> setStatus(int tableId, String status) async {
    final db = await DbHelper.instance.db;
    await db.update('restaurant_tables', {'status': status},
        where: 'id = ?', whereArgs: [tableId]);
  }

  Future<void> deleteTable(int tableId) async {
    final db = await DbHelper.instance.db;
    await db.delete('restaurant_tables', where: 'id = ?', whereArgs: [tableId]);
  }
}
