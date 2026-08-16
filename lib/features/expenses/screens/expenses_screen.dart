// ─────────────────────────────────────────────────────────────────────────────
// lib/features/expenses/screens/expenses_screen.dart
//
// Record and review shop expenses (rent, electricity, transport, etc.).
// Feeds the expense totals already shown in Reports.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/database/db_helper.dart';

const _brand = Color(0xFF185FA5);
const _ink = Color(0xFF14223A);
const _muted = Color(0xFF6B7280);
const _alert = Color(0xFFC2410C);
final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

// Common kirana expense categories → icon.
const _categories = <String, IconData>{
  'Rent': Icons.home_outlined,
  'Electricity': Icons.bolt_outlined,
  'Transport': Icons.local_shipping_outlined,
  'Salary': Icons.people_outline,
  'Stock purchase': Icons.inventory_2_outlined,
  'Tea / Food': Icons.local_cafe_outlined,
  'Maintenance': Icons.build_outlined,
  'Other': Icons.more_horiz,
};

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  List<Map<String, dynamic>> _expenses = [];
  double _total = 0;
  bool _loading = true;
  bool _monthOnly = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final db = await DbHelper.instance.db;
    String where = '';
    if (_monthOnly) {
      final now = DateTime.now();
      final first = DateFormat('yyyy-MM-dd').format(DateTime(now.year, now.month, 1));
      where = "WHERE date(created_at) >= '$first'";
    }
    final rows = await db
        .rawQuery("SELECT * FROM expenses $where ORDER BY created_at DESC");
    double t = 0;
    for (final r in rows) {
      t += (r['amount'] as num?)?.toDouble() ?? 0;
    }
    if (mounted) {
      setState(() {
        _expenses = rows;
        _total = t;
        _loading = false;
      });
    }
  }

  Future<void> _delete(int id) async {
    final db = await DbHelper.instance.db;
    await db.delete('expenses', where: 'id = ?', whereArgs: [id]);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: const Text('Expenses'),
        backgroundColor: const Color(0xFFF4F6F8),
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _monthOnly = !_monthOnly);
              _load();
            },
            child: Text(_monthOnly ? 'This month' : 'All',
                style: const TextStyle(
                    color: _brand, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _brand,
        onPressed: _openAddSheet,
        icon: const Icon(Icons.add),
        label: const Text('Add expense'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          // Total card
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _alert.withOpacity(0.10),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_monthOnly ? "This month's expenses" : 'Total expenses',
                    style: const TextStyle(fontSize: 12.5, color: _muted)),
                const SizedBox(height: 4),
                Text(_inr.format(_total),
                    style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: _alert)),
              ],
            ),
          ),
          Expanded(
            child: _expenses.isEmpty
                ? _empty()
                : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
              itemCount: _expenses.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _row(_expenses[i]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.receipt_long_outlined, size: 44, color: Colors.grey.shade300),
        const SizedBox(height: 10),
        const Text('No expenses recorded',
            style: TextStyle(fontWeight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 3),
        const Text('Tap "Add expense" to record one',
            style: TextStyle(fontSize: 12.5, color: _muted)),
      ],
    ),
  );

  Widget _row(Map<String, dynamic> e) {
    final cat = e['category'] as String? ?? 'Other';
    final icon = _categories[cat] ?? Icons.more_horiz;
    final date = DateTime.tryParse(e['created_at']?.toString() ?? '');
    final notes = (e['notes'] as String?)?.trim() ?? '';
    final sub = [
      if (date != null) DateFormat('dd MMM').format(date),
      if (notes.isNotEmpty) notes,
    ].join('  ·  ');
    return Dismissible(
      key: ValueKey(e['id']),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
            color: const Color(0xFFFAECE7),
            borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.delete_outline, color: _alert),
      ),
      onDismissed: (_) => _delete(e['id'] as int),
      child: Container(
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: const Color(0xFFE6F1FB),
                borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 18, color: _brand),
          ),
          title: Text(cat,
              style: const TextStyle(fontWeight: FontWeight.w600, color: _ink)),
          subtitle: sub.isEmpty ? null : Text(sub,
              style: const TextStyle(fontSize: 12, color: _muted)),
          trailing: Text(_inr.format((e['amount'] as num?) ?? 0),
              style: const TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 15, color: _ink)),
        ),
      ),
    );
  }

  // ── Add expense bottom sheet ────────────────────────────────────────────────
  void _openAddSheet() {
    String category = _categories.keys.first;
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime date = DateTime.now();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetCtx) {
        return StatefulBuilder(builder: (sheetCtx, setSheet) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
                20, 18, 20, MediaQuery.of(sheetCtx).viewInsets.bottom + 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Center(
                  child: Text('Add expense',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700, color: _ink)),
                ),
                const SizedBox(height: 16),
                const Text('Category',
                    style: TextStyle(fontWeight: FontWeight.w600, color: _ink)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _categories.keys.map((c) {
                    final sel = c == category;
                    return ChoiceChip(
                      label: Text(c),
                      selected: sel,
                      onSelected: (_) => setSheet(() => category = c),
                      selectedColor: _brand,
                      labelStyle: TextStyle(
                          color: sel ? Colors.white : _ink, fontSize: 12.5),
                      backgroundColor: const Color(0xFFF0F2F5),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Amount (₹)',
                    filled: true,
                    fillColor: const Color(0xFFF6F7F9),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(
                    labelText: 'Note (optional)',
                    filled: true,
                    fillColor: const Color(0xFFF6F7F9),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: sheetCtx,
                      initialDate: date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) setSheet(() => date = picked);
                  },
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today, size: 16, color: _muted),
                      const SizedBox(width: 8),
                      Text(DateFormat('dd MMM yyyy').format(date),
                          style: const TextStyle(color: _ink)),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: _brand,
                        padding: const EdgeInsets.symmetric(vertical: 14)),
                    onPressed: () async {
                      final amt = double.tryParse(amountCtrl.text.trim());
                      if (amt == null || amt <= 0) {
                        ScaffoldMessenger.of(sheetCtx).showSnackBar(
                          const SnackBar(content: Text('Enter a valid amount')),
                        );
                        return;
                      }
                      final db = await DbHelper.instance.db;
                      // keep the chosen date but stamp a real time so ordering is stable
                      final ts = DateTime(date.year, date.month, date.day,
                          DateTime.now().hour, DateTime.now().minute);
                      await db.insert('expenses', {
                        'category': category,
                        'amount': amt,
                        'notes': notesCtrl.text.trim(),
                        'created_at': ts.toIso8601String(),
                      });
                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                      _load();
                    },
                    child: const Text('Save expense'),
                  ),
                ),
              ],
            ),
          );
        });
      },
    );
  }
}