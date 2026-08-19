// ─────────────────────────────────────────────────────────────────────────────
// lib/core/repositories/inventory_repository.dart
//
// Phase 0 (repository extraction). Product add/edit/soft-delete moved out of
// add_product_screen.dart. No behavior change here (these writes were already
// single-statement, nothing to make atomic) — this is purely establishing the
// same seam pattern as BillingRepository/CustomerRepository so future work
// (Supabase sync outbox, multi-vertical custom_attributes) has one place to
// hook into instead of being spread across screens.
//
// Phase 5 additions: customAttributes (JSON-encoded, stored in the
// products.custom_attributes column added in db_helper v3), plus IMEI/serial
// unit tracking (product_units) for Mobile Shop/Electronics and batch/expiry
// tracking (product_batches) for FMCG. Kept as simple CRUD here — no
// atomicity concerns since each is a single insert, unlike BillingRepository.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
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
    Map<String, dynamic>? customAttributes,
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
      'custom_attributes':
          customAttributes != null ? jsonEncode(customAttributes) : null,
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

  // ── Mobile Shop / Electronics: IMEI/serial per-unit tracking ──────────

  /// Adds one unit (one IMEI/serial number) for a product. Called once per
  /// physical unit — a product with stock=5 that's IMEI-tracked should have
  /// 5 rows here, one per device.
  Future<int> addProductUnit({
    required int productId,
    required String identifier,
    String identifierType = 'imei',
    int? warrantyMonths,
  }) async {
    final db = await DbHelper.instance.db;
    return db.insert('product_units', {
      'product_id': productId,
      'identifier': identifier,
      'identifier_type': identifierType,
      'status': 'in_stock',
      'warranty_months': warrantyMonths,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> listProductUnits(int productId,
      {String status = 'in_stock'}) async {
    final db = await DbHelper.instance.db;
    return db.query('product_units',
        where: 'product_id = ? AND status = ?',
        whereArgs: [productId, status],
        orderBy: 'created_at ASC');
  }

  // ── FMCG: batch/expiry tracking ────────────────────────────────────────

  Future<int> addProductBatch({
    required int productId,
    required String batchNo,
    String? expiryDate,
    required double qty,
  }) async {
    final db = await DbHelper.instance.db;
    return db.insert('product_batches', {
      'product_id': productId,
      'batch_no': batchNo,
      'expiry_date': expiryDate,
      'qty': qty,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// Batches expiring within [withinDays] days, soonest first — used for a
  /// "batches expiring soon" alert (design doc §5.1).
  Future<List<Map<String, dynamic>>> listExpiringBatches(
      {int withinDays = 30}) async {
    final db = await DbHelper.instance.db;
    final cutoff =
        DateTime.now().add(Duration(days: withinDays)).toIso8601String();
    return db.rawQuery('''
      SELECT pb.*, p.name as product_name FROM product_batches pb
      JOIN products p ON p.id = pb.product_id
      WHERE pb.expiry_date IS NOT NULL AND pb.expiry_date <= ? AND pb.qty > 0
      ORDER BY pb.expiry_date ASC
    ''', [cutoff]);
  }

  Future<List<Map<String, dynamic>>> listProductBatches(int productId) async {
    final db = await DbHelper.instance.db;
    return db.query('product_batches',
        where: 'product_id = ? AND qty > 0',
        whereArgs: [productId],
        orderBy: 'expiry_date ASC');
  }
}
