import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/l10n/app_localizations.dart';

/// Coerce a DB numeric (which SQLite may return as int OR double) to int safely.
/// This is the fix for "type 'double' is not a subtype of type 'int?'": never
/// hard-cast `as int?` on a value that might come back as a double.
int _asInt(dynamic v, [int fallback = 0]) =>
    v == null ? fallback : (v is int ? v : (v as num).toInt());

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _loading = true;
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = await DbHelper.instance.db;
    final result = await db.rawQuery(
      "SELECT * FROM products WHERE is_active = 1 ORDER BY name ASC",
    );
    if (mounted) {
      setState(() {
        _products = result;
        _filtered = result;
        _loading = false;
      });
    }
  }

  void _search(String q) {
    setState(() {
      _filtered = q.isEmpty
          ? _products
          : _products
          .where((p) =>
          p['name'].toString().toLowerCase().contains(q.toLowerCase()))
          .toList();
    });
  }

  Color _stockColor(Map<String, dynamic> p) {
    final stock = _asInt(p['stock']);
    final alert = _asInt(p['low_stock_alert'], 5);
    if (stock <= 0) return const Color(0xFFFAECE7);
    if (stock <= alert) return const Color(0xFFFAEEDA);
    return const Color(0xFFEAF3DE);
  }

  Color _stockTextColor(Map<String, dynamic> p) {
    final stock = _asInt(p['stock']);
    final alert = _asInt(p['low_stock_alert'], 5);
    if (stock <= 0) return const Color(0xFF712B13);
    if (stock <= alert) return const Color(0xFF633806);
    return const Color(0xFF27500A);
  }

  String _stockLabel(BuildContext context, Map<String, dynamic> p) {
    final stock = _asInt(p['stock']);
    final alert = _asInt(p['low_stock_alert'], 5);
    if (stock <= 0) return context.tr('inv_out');
    if (stock <= alert) return context.tr('inv_low');
    return context.tr('inv_ok');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(context.tr('inv_title'),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: () async {
              await context.push('/inventory/import');
              _load();
            },
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: context.tr('inv_import_excel'),
          ),
          TextButton.icon(
            onPressed: () async {
              await context.push('/inventory/add');
              _load();
            },
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.tr('inv_add')),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _search,
              decoration: InputDecoration(
                hintText: context.tr('inv_search_hint'),
                prefixIcon: const Icon(Icons.search, size: 20),
                filled: true,
                fillColor: const Color(0xFFF5F5F5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),

          // Stats row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                _chip('${context.tr('bill_total')}: ${_products.length}',
                    Colors.grey.shade200, Colors.black87),
                const SizedBox(width: 8),
                _chip(
                  '${context.tr('inv_low')}: ${_products.where((p) => _asInt(p['stock']) <= _asInt(p['low_stock_alert'], 5) && _asInt(p['stock']) > 0).length}',
                  const Color(0xFFFAEEDA),
                  const Color(0xFF633806),
                ),
                const SizedBox(width: 8),
                _chip(
                  '${context.tr('inv_out')}: ${_products.where((p) => _asInt(p['stock']) <= 0).length}',
                  const Color(0xFFFAECE7),
                  const Color(0xFF712B13),
                ),
              ],
            ),
          ),

          // Product list
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _filtered.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inventory_2_outlined,
                      size: 64, color: Colors.grey[300]),
                  const SizedBox(height: 12),
                  Text(context.tr('inv_none'),
                      style: const TextStyle(color: Colors.grey)),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () async {
                      await context.push('/inventory/add');
                      _load();
                    },
                    child: Text(context.tr('inv_add_first')),
                  ),
                ],
              ),
            )
                : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _filtered.length,
                separatorBuilder: (_, __) =>
                const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final p = _filtered[i];
                  return GestureDetector(
                    onTap: () async {
                      await context.push('/inventory/add',
                          extra: p);
                      _load();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          // Avatar
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE6F1FB),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              p['name'].toString().length >= 2
                                  ? p['name'].toString().substring(0, 2).toUpperCase()
                                  : p['name'].toString().toUpperCase(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF185FA5),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Name & price
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p['name'].toString(),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                        fontSize: 14)),
                                const SizedBox(height: 2),
                                Text(
                                  '₹${p['selling_price']} • ${context.tr('bill_stock_word')}: ${_asInt(p['stock'])} ${p['unit'] ?? ''}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey[600]),
                                ),
                              ],
                            ),
                          ),
                          // Stock badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: _stockColor(p),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _stockLabel(context, p),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _stockTextColor(p),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
        color: bg, borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: TextStyle(fontSize: 12, color: fg)),
  );
}