// ─────────────────────────────────────────────────────────────────────────────
// lib/core/repositories/inventory_repository.dart
//
// Phase 0 (repository extraction). Product add/edit/soft-delete moved out of
// add_product_screen.dart. No behavior change here (these writes were already
// single-statement, nothing to make atomic) — this is purely establishing the
// same seam pattern as BillingRepository/CustomerRepository so future work
// (Supabase sync outbox, multi-vertical custom_attributes) has one place to
// hook into instead of being spread across screens.
// ─────────────────────────────────────────────────────────────────────────────

import '../database/db_helper.dart';

class InventoryRepository {
  InventoryRepository._internal();
  static final InventoryRepository instance = InventoryRepository._internal();

  Future<int> saveProduct({
    int? id,
    required String name,
    String? hsnCode,
    String? category,
    required String unit,
    required double sellingPrice,
    double? purchasePrice,
    double? mrp,
    required double gstRate,
    required int stock,
    required int lowStockAlert,
    String? barcode,
  }) async {
    final db = await DbHelper.instance.db;
    final data = {
      'name': name,
      'hsn_code': hsnCode,
      'category': category,
      'unit': unit,
      'selling_price': sellingPrice,
      'purchase_price': purchasePrice,
      'mrp': mrp,
      'gst_rate': gstRate,
      'stock': stock,
      'low_stock_alert': lowStockAlert,
      'barcode': barcode,
      'is_active': 1,
      'created_at': DateTime.now().toIso8601String(),
    };

    if (id != null) {
      await db.update('products', data, where: 'id = ?', whereArgs: [id]);
      return id;
    }
    return db.insert('products', data);
  }

  Future<void> deactivateProduct(int id) async {
    final db = await DbHelper.instance.db;
    await db.update('products', {'is_active': 0},
        where: 'id = ?', whereArgs: [id]);
  }
}
