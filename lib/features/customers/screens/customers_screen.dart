import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/l10n/app_localizations.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<Map<String, dynamic>> _customers = [];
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
      "SELECT * FROM customers ORDER BY name ASC",
    );
    if (mounted) {
      setState(() {
        _customers = result;
        _filtered = result;
        _loading = false;
      });
    }
  }

  void _search(String q) {
    setState(() {
      _filtered = q.isEmpty
          ? _customers
          : _customers
          .where((c) =>
      c['name'].toString().toLowerCase().contains(q.toLowerCase()) ||
          (c['mobile'] ?? '').toString().contains(q))
          .toList();
    });
  }

  Future<void> _addCustomer() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => const _AddCustomerSheet(),
    );
    if (result == true) _load();
  }

  double get _totalDue =>
      _customers.fold(0, (s, c) => s + ((c['total_due'] as num?)?.toDouble() ?? 0));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(context.tr('nav_customers'),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: () async {
              await context.push('/customers-import');
              _load();
            },
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: context.tr('inv_import_excel'),
          ),
          TextButton.icon(
            onPressed: _addCustomer,
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.tr('inv_add')),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _search,
              decoration: InputDecoration(
                hintText: context.tr('cust_search_hint'),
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

          // Total udhaar banner
          if (_totalDue > 0)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFAECE7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(context.tr('cust_total_udhaar'),
                      style: const TextStyle(
                          color: Color(0xFF712B13), fontSize: 13)),
                  Text('₹${_totalDue.toStringAsFixed(0)}',
                      style: const TextStyle(
                          color: Color(0xFF712B13),
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),

          const SizedBox(height: 8),

          // Customer list
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _filtered.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.people_outline,
                      size: 64, color: Colors.grey[300]),
                  const SizedBox(height: 12),
                  Text(context.tr('cust_none_yet'),
                      style: const TextStyle(color: Colors.grey)),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _addCustomer,
                    child: Text(context.tr('cust_add_first')),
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
                  final c = _filtered[i];
                  final due = (c['total_due'] as num?)?.toDouble() ?? 0;
                  return GestureDetector(
                    onTap: () async {
                      await context.push('/customers/${c['id']}');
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
                          CircleAvatar(
                            radius: 22,
                            backgroundColor:
                            const Color(0xFFE6F1FB),
                            child: Text(
                              c['name']
                                  .toString()
                                  .substring(0, 1)
                                  .toUpperCase(),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF185FA5),
                                  fontSize: 16),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Info
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                              CrossAxisAlignment.start,
                              children: [
                                Text(c['name'],
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                        fontSize: 14)),
                                if (c['mobile'] != null &&
                                    c['mobile'].toString().isNotEmpty)
                                  Text(c['mobile'],
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey[600])),
                              ],
                            ),
                          ),
                          // Due badge
                          if (due > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAECE7),
                                borderRadius:
                                BorderRadius.circular(8),
                              ),
                              child: Text(
                                '₹${due.toStringAsFixed(0)} ${context.tr('cust_due_word')}',
                                style: const TextStyle(
                                    color: Color(0xFF712B13),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600),
                              ),
                            )
                          else if (due < 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF3DE),
                                borderRadius:
                                BorderRadius.circular(8),
                              ),
                              child: Text(
                                '₹${(-due).toStringAsFixed(0)} ${context.tr('cust_advance_word')}',
                                style: const TextStyle(
                                    color: Color(0xFF27500A),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600),
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF3DE),
                                borderRadius:
                                BorderRadius.circular(8),
                              ),
                              child: Text(context.tr('status_paid'),
                                  style: const TextStyle(
                                      color: Color(0xFF27500A),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                            ),
                          const SizedBox(width: 6),
                          const Icon(Icons.chevron_right,
                              color: Colors.grey, size: 18),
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
}

// ─── Add Customer Sheet ───────────────────────────────────────────────────────
class _AddCustomerSheet extends StatefulWidget {
  const _AddCustomerSheet();

  @override
  State<_AddCustomerSheet> createState() => _AddCustomerSheetState();
}

class _AddCustomerSheetState extends State<_AddCustomerSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final db = await DbHelper.instance.db;
    await db.insert('customers', {
      'name': _nameCtrl.text.trim(),
      'mobile': _mobileCtrl.text.trim(),
      'address': _addressCtrl.text.trim(),
      'total_due': 0,
      'created_at': DateTime.now().toIso8601String(),
    });
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('cust_add_new_full'),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameCtrl,
                decoration: _deco(context.tr('qa_name')),
                validator: (v) =>
                v == null || v.isEmpty ? context.tr('common_required') : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                decoration: _deco(context.tr('cust_mobile')),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _addressCtrl,
                decoration: _deco(context.tr('cust_address')),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF185FA5),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _saving
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(context.tr('cust_save_btn'),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _deco(String hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: const Color(0xFFF5F5F5),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide.none,
    ),
    contentPadding:
    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );
}