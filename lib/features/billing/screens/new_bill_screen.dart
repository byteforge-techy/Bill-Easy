import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/scanner/barcode_scanner_screen.dart';
import '../../../core/l10n/app_localizations.dart';
import '../widgets/qty_input_dialog.dart';

class NewBillScreen extends StatefulWidget {
  // Phase 5: set when this bill is being created from the restaurant
  // table/order flow (restaurant_tables_screen.dart). Both null/'retail'
  // for every other vertical — no behavior change there.
  final int? tableId;
  final String orderType;
  const NewBillScreen({super.key, this.tableId, this.orderType = 'retail'});

  @override
  State<NewBillScreen> createState() => _NewBillScreenState();
}

class _NewBillScreenState extends State<NewBillScreen> {
  final List<Map<String, dynamic>> _items = [];
  Map<String, dynamic>? _customer;
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _searchResults = [];
  double _discount = 0;
  final _discountCtrl = TextEditingController(text: '0');

  double get _subtotal => _items.fold(0, (s, i) => s + (i['base_amount'] as double));
  double get _totalGst => _items.fold(0, (s, i) => s + (i['gst_amount'] as double));
  double get _total => _subtotal + _totalGst - _discount;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _discountCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchProducts(String q) async {
    if (q.isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    final db = await DbHelper.instance.db;
    final results = await db.rawQuery(
      "SELECT * FROM products WHERE name LIKE ? AND is_active = 1 AND stock > 0 ORDER BY name LIMIT 10",
      ['%$q%'],
    );
    setState(() => _searchResults = results);
  }

  Future<void> _scanAndAdd() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code == null || code.isEmpty) return;
    final db = await DbHelper.instance.db;
    final res = await db.rawQuery(
      "SELECT * FROM products WHERE barcode = ? AND is_active = 1 LIMIT 1",
      [code],
    );
    if (res.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${context.tr('bill_no_product')} $code')),
        );
      }
      return;
    }
    _addProduct(res.first);
  }

  void _addProduct(Map<String, dynamic> p) {
    final availableStock = (p['stock'] as int? ?? 0).toDouble();
    final idx = _items.indexWhere((i) => i['product_id'] == p['id']);
    final currentQty = idx >= 0 ? (_items[idx]['qty'] as double) : 0.0;

    if (currentQty >= availableStock) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            '⚠️ ${context.tr('bill_only')} ${availableStock.toInt()} ${p['unit'] ?? 'pcs'} ${context.tr('bill_available')}'),
        backgroundColor: const Color(0xFFA32D2D),
        duration: const Duration(seconds: 2),
      ));
      return;
    }

    final price = (p['selling_price'] as num).toDouble();
    final gstRate = (p['gst_rate'] as num?)?.toDouble() ?? 0;

    setState(() {
      if (idx >= 0) {
        _items[idx] = _calcItem(_items[idx], currentQty + 1);
      } else {
        _items.add({
          'product_id': p['id'],
          'name': p['name'],
          'unit': p['unit'] ?? 'piece',
          'selling_price': price,
          'gst_rate': gstRate,
          'max_stock': availableStock,
          'qty': 1.0,
          'gst_amount': (price * gstRate) / (100 + gstRate),
          'base_amount': price - (price * gstRate) / (100 + gstRate),
          'total': price,
        });
      }
      _searchCtrl.clear();
      _searchResults = [];
    });
  }

  Map<String, dynamic> _calcItem(Map<String, dynamic> item, double qty) {
    final price = item['selling_price'] as double;
    final gstRate = item['gst_rate'] as double;
    final total = price * qty;
    final gstAmt = (total * gstRate) / (100 + gstRate);
    return {
      ...item,
      'qty': qty,
      'total': total,
      'gst_amount': gstAmt,
      'base_amount': total - gstAmt,
    };
  }

  void _updateQty(int idx, double qty) {
    if (qty <= 0) {
      setState(() => _items.removeAt(idx));
      return;
    }
    final maxStock = (_items[idx]['max_stock'] as double?) ?? 9999;
    if (qty > maxStock) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            '⚠️ ${context.tr('bill_only')} ${maxStock.toInt()} ${_items[idx]['unit'] ?? 'pcs'} ${context.tr('bill_available')}'),
        backgroundColor: const Color(0xFFA32D2D),
        duration: const Duration(seconds: 2),
      ));
      return;
    }
    setState(() => _items[idx] = _calcItem(_items[idx], qty));
  }

  Future<void> _pickCustomer() async {
    final db = await DbHelper.instance.db;
    final customers = await db.rawQuery(
        "SELECT * FROM customers ORDER BY name ASC");

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _CustomerPicker(
        customers: customers,
        onSelect: (c) {
          setState(() => _customer = c);
          Navigator.pop(context);
        },
        onWalkIn: () {
          setState(() => _customer = null);
          Navigator.pop(context);
        },
        onAddNew: () async {
          Navigator.pop(context);
          final newCustomer = await showModalBottomSheet<Map<String, dynamic>?>(
            context: context,
            isScrollControlled: true,
            shape: const RoundedRectangleBorder(
                borderRadius:
                BorderRadius.vertical(top: Radius.circular(16))),
            builder: (_) => const _QuickAddCustomerSheet(),
          );
          if (newCustomer != null && mounted) {
            setState(() => _customer = newCustomer);
          }
        },
      ),
    );
  }

  void _proceed() {
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('bill_add_one_item'))),
      );
      return;
    }
    context.push('/billing/payment', extra: {
      'items': _items,
      'customer': _customer,
      'subtotal': _subtotal,
      'total_gst': _totalGst,
      'discount': _discount,
      'total_amount': _total,
      'table_id': widget.tableId,
      'order_type': widget.orderType,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(context.tr('bill_new_title'),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (_items.isNotEmpty)
            TextButton(
              onPressed: () => setState(() {
                _items.clear();
                _customer = null;
                _discount = 0;
                _discountCtrl.text = '0';
              }),
              child: Text(context.tr('bill_clear'),
                  style: const TextStyle(color: Colors.red)),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Customer selector
                  GestureDetector(
                    onTap: _pickCustomer,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.person_outline,
                              color: Color(0xFF185FA5), size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _customer != null
                                  ? _customer!['name']
                                  : context.tr('bill_walkin_select'),
                              style: TextStyle(
                                color: _customer != null
                                    ? Colors.black87
                                    : Colors.grey,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          const Icon(Icons.chevron_right,
                              color: Colors.grey, size: 20),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Product search
                  Text(context.tr('bill_add_items'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _searchCtrl,
                    onChanged: _searchProducts,
                    decoration: InputDecoration(
                      hintText: context.tr('bill_search_hint'),
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.qr_code_scanner_rounded,
                            color: Color(0xFF185FA5), size: 22),
                        tooltip: context.tr('bill_scan'),
                        onPressed: _scanAndAdd,
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: Colors.grey.shade200),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: Colors.grey.shade200),
                      ),
                      contentPadding:
                      const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),

                  // Search results
                  if (_searchResults.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _searchResults.length,
                        separatorBuilder: (_, __) =>
                        const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final p = _searchResults[i];
                          return ListTile(
                            dense: true,
                            title: Text(p['name'],
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500)),
                            subtitle: Text(
                                '₹${p['selling_price']} • ${context.tr('bill_stock_word')}: ${p['stock']}',
                                style: const TextStyle(fontSize: 12)),
                            trailing: const Icon(Icons.add_circle,
                                color: Color(0xFF185FA5)),
                            onTap: () => _addProduct(p),
                          );
                        },
                      ),
                    ),

                  const SizedBox(height: 16),

                  // Bill items
                  if (_items.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(context.tr('bill_search_above'),
                            style: const TextStyle(color: Colors.grey)),
                      ),
                    )
                  else ...[
                    Text(context.tr('bill_items_title'),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) =>
                        const Divider(height: 1),
                        itemBuilder: (_, i) => _BillItemTile(
                          item: _items[i],
                          onQtyChange: (q) => _updateQty(i, q),
                          onRemove: () =>
                              setState(() => _items.removeAt(i)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Discount
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Text(context.tr('bill_discount'),
                              style: const TextStyle(fontSize: 14)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _discountCtrl,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.right,
                              onChanged: (v) => setState(
                                      () => _discount = double.tryParse(v) ?? 0),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: const Color(0xFFF5F5F5),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide.none,
                                ),
                                contentPadding:
                                const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 8),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Bill summary
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          _summaryRow(context.tr('bill_subtotal'),
                              '₹${_subtotal.toStringAsFixed(2)}'),
                          if (_totalGst > 0) ...[
                            _summaryRow('CGST',
                                '₹${(_totalGst / 2).toStringAsFixed(2)}'),
                            _summaryRow('SGST',
                                '₹${(_totalGst / 2).toStringAsFixed(2)}'),
                          ],
                          if (_discount > 0)
                            _summaryRow(
                                context.tr('bill_discount_label'),
                                '-₹${_discount.toStringAsFixed(2)}',
                                color: Colors.green),
                          const Divider(),
                          _summaryRow(
                            context.tr('bill_total'),
                            '₹${_total.toStringAsFixed(2)}',
                            bold: true,
                            color: const Color(0xFF185FA5),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),

          // Proceed button
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            color: Colors.white,
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _items.isEmpty ? null : _proceed,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF185FA5),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey.shade300,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(
                  _items.isEmpty
                      ? context.tr('bill_add_to_proceed')
                      : '${context.tr('bill_proceed')}  ₹${_total.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value,
      {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight:
                  bold ? FontWeight.w600 : FontWeight.normal)),
          Text(value,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight:
                  bold ? FontWeight.w600 : FontWeight.normal,
                  color: color)),
        ],
      ),
    );
  }
}

// ─── Bill Item Tile ───────────────────────────────────────────────────────────
class _BillItemTile extends StatelessWidget {
  final Map<String, dynamic> item;
  final ValueChanged<double>  onQtyChange;
  final VoidCallback onRemove;

  const _BillItemTile({
    required this.item,
    required this.onQtyChange,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item['name'],
                    style: const TextStyle(
                        fontWeight: FontWeight.w500, fontSize: 14)),
                Text(
                  '₹${item['selling_price']} × ${item['qty']} ${item['unit']}',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                if ((item['gst_rate'] as double) > 0)
                  Text(
                    'GST ${item['gst_rate']}% = ₹${(item['gst_amount'] as double).toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
              ],
            ),
          ),
          // Qty controls
          QtyControl(item: item, onQtyChange: onQtyChange),
          const SizedBox(width: 10),
          Text('₹${(item['total'] as double).toStringAsFixed(0)}',
              style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF185FA5))),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onRemove,
            child: const Icon(Icons.close, size: 18, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

// ─── Customer Picker ──────────────────────────────────────────────────────────
class _CustomerPicker extends StatefulWidget {
  final List<Map<String, dynamic>> customers;
  final ValueChanged<Map<String, dynamic>> onSelect;
  final VoidCallback onWalkIn;
  final VoidCallback onAddNew;

  const _CustomerPicker({
    required this.customers,
    required this.onSelect,
    required this.onWalkIn,
    required this.onAddNew,
  });

  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  List<Map<String, dynamic>> _filtered = [];
  final _ctrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filtered = widget.customers;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.65,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Handle bar
            Container(
              width: 40, height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Title + Add new button
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(context.tr('cust_select'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
                TextButton.icon(
                  onPressed: widget.onAddNew,
                  icon: const Icon(Icons.person_add_outlined,
                      size: 16, color: Color(0xFF185FA5)),
                  label: Text(context.tr('cust_add_new'),
                      style: const TextStyle(
                          color: Color(0xFF185FA5), fontSize: 13)),
                  style: TextButton.styleFrom(
                    backgroundColor: const Color(0xFFE6F1FB),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Search
            TextField(
              controller: _ctrl,
              onChanged: (q) => setState(() {
                _filtered = q.isEmpty
                    ? widget.customers
                    : widget.customers
                    .where((c) =>
                c['name']
                    .toString()
                    .toLowerCase()
                    .contains(q.toLowerCase()) ||
                    (c['mobile'] ?? '')
                        .toString()
                        .contains(q))
                    .toList();
              }),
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
            const SizedBox(height: 8),

            // Walk-in
            ListTile(
              leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE6F1FB),
                  child: Icon(Icons.person_outline,
                      color: Color(0xFF185FA5))),
              title: Text(context.tr('cust_walkin')),
              subtitle: Text(context.tr('cust_walkin_sub')),
              onTap: widget.onWalkIn,
            ),
            const Divider(),

            // List
            Expanded(
              child: _filtered.isEmpty
                  ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.people_outline,
                      size: 48, color: Colors.grey[300]),
                  const SizedBox(height: 8),
                  Text(context.tr('cust_none'),
                      style: const TextStyle(color: Colors.grey)),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: widget.onAddNew,
                    icon: const Icon(Icons.person_add_outlined,
                        size: 16),
                    label: Text(context.tr('cust_add_new_full')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF185FA5),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              )
                  : ListView.builder(
                itemCount: _filtered.length,
                itemBuilder: (_, i) {
                  final c = _filtered[i];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFE6F1FB),
                      child: Text(
                        c['name']
                            .toString()
                            .substring(0, 1)
                            .toUpperCase(),
                        style: const TextStyle(
                            color: Color(0xFF185FA5),
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                    title: Text(c['name']),
                    subtitle: Text(c['mobile'] ?? ''),
                    trailing: (c['total_due'] as num?) != null &&
                        (c['total_due'] as num) > 0
                        ? Text(
                      '₹${c['total_due']} ${context.tr('cust_due_word')}',
                      style: const TextStyle(
                          color: Colors.red, fontSize: 12),
                    )
                        : null,
                    onTap: () => widget.onSelect(c),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Quick Add Customer Sheet ─────────────────────────────────────────────────
class _QuickAddCustomerSheet extends StatefulWidget {
  const _QuickAddCustomerSheet();

  @override
  State<_QuickAddCustomerSheet> createState() =>
      _QuickAddCustomerSheetState();
}

class _QuickAddCustomerSheetState extends State<_QuickAddCustomerSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final db = await DbHelper.instance.db;
    final id = await db.insert('customers', {
      'name': _nameCtrl.text.trim(),
      'mobile': _mobileCtrl.text.trim(),
      'total_due': 0,
      'created_at': DateTime.now().toIso8601String(),
    });

    if (!mounted) return;
    Navigator.pop(context, {
      'id': id,
      'name': _nameCtrl.text.trim(),
      'mobile': _mobileCtrl.text.trim(),
      'total_due': 0,
    });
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
              Center(
                child: Container(
                  width: 40, height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(context.tr('qa_title'),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(context.tr('qa_sub'),
                  style:
                  TextStyle(fontSize: 12, color: Colors.grey[600])),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: _deco(context.tr('qa_name')),
                validator: (v) =>
                v == null || v.isEmpty ? context.tr('qa_name_req') : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                decoration: _deco(context.tr('qa_mobile')),
              ),
              const SizedBox(height: 16),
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
                      ? const CircularProgressIndicator(
                      color: Colors.white)
                      : Text(context.tr('qa_save'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w600)),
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