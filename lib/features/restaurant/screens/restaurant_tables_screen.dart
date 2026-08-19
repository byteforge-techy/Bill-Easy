// ─────────────────────────────────────────────────────────────────────────
// lib/features/restaurant/screens/restaurant_tables_screen.dart
// Phase 5, first pass at restaurant billing. See TableRepository for scope
// notes on what's deliberately not built yet (merging, KOT, live order
// preview per table).
// ─────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/repositories/table_repository.dart';

class RestaurantTablesScreen extends StatefulWidget {
  const RestaurantTablesScreen({super.key});

  @override
  State<RestaurantTablesScreen> createState() =>
      _RestaurantTablesScreenState();
}

class _RestaurantTablesScreenState extends State<RestaurantTablesScreen> {
  List<Map<String, dynamic>> _tables = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final tables = await TableRepository.instance.listTables();
    if (!mounted) return;
    setState(() {
      _tables = tables;
      _loading = false;
    });
  }

  Future<void> _addTable() async {
    final nameCtrl = TextEditingController();
    final seatsCtrl = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Add table'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Table name / number'),
              autofocus: true,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: seatsCtrl,
              decoration: const InputDecoration(labelText: 'Seats (optional)'),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Add')),
        ],
      ),
    );
    if (result != true || nameCtrl.text.trim().isEmpty) return;
    await TableRepository.instance.addTable(
      name: nameCtrl.text.trim(),
      seats: int.tryParse(seatsCtrl.text),
    );
    _load();
  }

  Future<void> _openTable(Map<String, dynamic> table) async {
    await TableRepository.instance.setStatus(table['id'] as int, 'occupied');
    if (!mounted) return;
    await context.push('/billing/new', extra: {
      'tableId': table['id'],
      'orderType': 'dine_in',
    });
    // Refresh on return — payment_screen frees the table once the bill is
    // paid, so status may have changed while we were away.
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Tables',
            style: TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addTable,
        backgroundColor: const Color(0xFF185FA5),
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _tables.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.table_restaurant_outlined,
                          size: 48, color: Colors.grey),
                      const SizedBox(height: 12),
                      const Text('No tables yet',
                          style: TextStyle(color: Colors.grey)),
                      const SizedBox(height: 8),
                      TextButton(
                          onPressed: _addTable,
                          child: const Text('Add your first table')),
                    ],
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.9,
                  ),
                  itemCount: _tables.length,
                  itemBuilder: (context, i) {
                    final t = _tables[i];
                    final occupied = t['status'] == 'occupied';
                    return InkWell(
                      onTap: () => _openTable(t),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        decoration: BoxDecoration(
                          color: occupied
                              ? const Color(0xFFFFF1E6)
                              : const Color(0xFFE9F7EF),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: occupied
                                ? const Color(0xFFE8934A)
                                : const Color(0xFF1D9E75),
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.table_restaurant,
                              color: occupied
                                  ? const Color(0xFFE8934A)
                                  : const Color(0xFF1D9E75),
                              size: 28,
                            ),
                            const SizedBox(height: 6),
                            Text(t['name'] as String,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            if (t['seats'] != null)
                              Text('${t['seats']} seats',
                                  style: const TextStyle(
                                      fontSize: 11, color: Colors.grey)),
                            const SizedBox(height: 4),
                            Text(
                              occupied ? 'Occupied' : 'Free',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: occupied
                                    ? const Color(0xFFE8934A)
                                    : const Color(0xFF1D9E75),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
