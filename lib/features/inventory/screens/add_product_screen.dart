import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/scanner/barcode_scanner_screen.dart';
import '../../../core/l10n/app_localizations.dart';

class AddProductScreen extends StatefulWidget {
  final dynamic product; // null = add new, Map = edit existing
  const AddProductScreen({super.key, this.product});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _sellingCtrl = TextEditingController();
  final _purchaseCtrl = TextEditingController();
  final _mrpCtrl = TextEditingController();
  final _stockCtrl = TextEditingController();
  final _alertCtrl = TextEditingController(text: '5');
  final _hsnCtrl = TextEditingController();
  final _barcodeCtrl = TextEditingController();

  String _unit = 'piece';
  String _category = 'General';
  double _gstRate = 0;
  bool _saving = false;
  bool get _isEdit => widget.product != null;

  final _units = ['piece', 'kg', 'g', 'litre', 'ml', 'box', 'dozen', 'pack'];
  final _categories = ['General', 'Grocery', 'Dairy', 'Beverages', 'Snacks', 'Personal Care', 'Household', 'Other'];
  final _gstRates = [0.0, 5.0, 12.0, 18.0, 28.0];

  @override
  void initState() {
    super.initState();
    if (_isEdit) _prefill();
  }

  void _prefill() {
    final p = widget.product as Map<String, dynamic>;
    _nameCtrl.text = p['name'] ?? '';
    _sellingCtrl.text = p['selling_price']?.toString() ?? '';
    _purchaseCtrl.text = p['purchase_price']?.toString() ?? '';
    _mrpCtrl.text = p['mrp']?.toString() ?? '';
    _stockCtrl.text = p['stock']?.toString() ?? '0';
    _alertCtrl.text = p['low_stock_alert']?.toString() ?? '5';
    _hsnCtrl.text = p['hsn_code'] ?? '';
    _barcodeCtrl.text = p['barcode'] ?? '';
    _unit = p['unit'] ?? 'piece';
    _category = p['category'] ?? 'General';
    _gstRate = (p['gst_rate'] as num?)?.toDouble() ?? 0;
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); _sellingCtrl.dispose(); _purchaseCtrl.dispose();
    _mrpCtrl.dispose(); _stockCtrl.dispose(); _alertCtrl.dispose();
    _hsnCtrl.dispose(); _barcodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final db = await DbHelper.instance.db;
    final data = {
      'name': _nameCtrl.text.trim(),
      'hsn_code': _hsnCtrl.text.trim(),
      'category': _category,
      'unit': _unit,
      'selling_price': double.tryParse(_sellingCtrl.text) ?? 0,
      'purchase_price': double.tryParse(_purchaseCtrl.text),
      'mrp': double.tryParse(_mrpCtrl.text),
      'gst_rate': _gstRate,
      'stock': int.tryParse(_stockCtrl.text) ?? 0,
      'low_stock_alert': int.tryParse(_alertCtrl.text) ?? 5,
      'barcode': _barcodeCtrl.text.trim(),
      'is_active': 1,
      'created_at': DateTime.now().toIso8601String(),
    };

    if (_isEdit) {
      await db.update('products', data,
          where: 'id = ?', whereArgs: [(widget.product as Map)['id']]);
    } else {
      await db.insert('products', data);
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_isEdit
            ? context.tr('prod_updated')
            : context.tr('prod_added')),
        backgroundColor: const Color(0xFF1D9E75),
      ),
    );
    context.pop();
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(context.tr('prod_delete_title')),
        content: Text(context.tr('prod_delete_msg')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(context.tr('common_cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(context.tr('common_delete'),
                style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final db = await DbHelper.instance.db;
    await db.update('products', {'is_active': 0},
        where: 'id = ?', whereArgs: [(widget.product as Map)['id']]);

    if (!mounted) return;
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(
            _isEdit
                ? context.tr('prod_edit_title')
                : context.tr('dash_add_product'),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (_isEdit)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              _section(context.tr('prod_sec_basic')),
              _field(context.tr('prod_name'), _nameCtrl,
                  hint: context.tr('prod_name_hint'),
                  validator: (v) =>
                  v == null || v.isEmpty ? context.tr('common_required') : null),
              const SizedBox(height: 12),

              // Category
              _label(context.tr('prod_category')),
              DropdownButtonFormField<String>(
                value: _category,
                decoration: _inputDeco(''),
                items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) => setState(() => _category = v!),
              ),
              const SizedBox(height: 12),

              // Unit
              _label(context.tr('prod_unit')),
              DropdownButtonFormField<String>(
                value: _unit,
                decoration: _inputDeco(''),
                items: _units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                onChanged: (v) => setState(() => _unit = v!),
              ),
              const SizedBox(height: 20),

              _section(context.tr('prod_sec_pricing')),
              Row(children: [
                Expanded(child: _field(context.tr('prod_selling'), _sellingCtrl,
                    hint: '₹0.00', type: TextInputType.number,
                    validator: (v) =>
                    v == null || v.isEmpty ? context.tr('common_required') : null)),
                const SizedBox(width: 12),
                Expanded(child: _field(context.tr('prod_purchase'), _purchaseCtrl,
                    hint: '₹0.00', type: TextInputType.number)),
              ]),
              const SizedBox(height: 12),
              _field('MRP', _mrpCtrl, hint: '₹0.00', type: TextInputType.number),
              const SizedBox(height: 12),

              // GST rate
              _label(context.tr('prod_gst_rate')),
              Wrap(
                spacing: 8,
                children: _gstRates.map((r) => ChoiceChip(
                  label: Text('${r.toInt()}%'),
                  selected: _gstRate == r,
                  onSelected: (_) => setState(() => _gstRate = r),
                  selectedColor: const Color(0xFFE6F1FB),
                  labelStyle: TextStyle(
                    color: _gstRate == r ? const Color(0xFF185FA5) : Colors.grey[700],
                    fontWeight: _gstRate == r ? FontWeight.w600 : FontWeight.normal,
                  ),
                )).toList(),
              ),
              const SizedBox(height: 20),

              _section(context.tr('bill_stock_word')),
              Row(children: [
                Expanded(child: _field(context.tr('prod_opening_stock'), _stockCtrl,
                    hint: '0', type: TextInputType.number)),
                const SizedBox(width: 12),
                Expanded(child: _field(context.tr('prod_low_alert'), _alertCtrl,
                    hint: '5', type: TextInputType.number)),
              ]),
              const SizedBox(height: 20),

              _section(context.tr('prod_sec_gst_barcode')),
              Row(children: [
                Expanded(child: _field(context.tr('prod_hsn'), _hsnCtrl,
                    hint: context.tr('prod_hsn_hint'))),
                const SizedBox(width: 12),
                Expanded(child: _field(context.tr('prod_barcode'), _barcodeCtrl,
                    hint: context.tr('prod_barcode_hint'))),
                IconButton(
                  icon: const Icon(Icons.qr_code_scanner, color: Color(0xFF185FA5)),
                  tooltip: context.tr('bill_scan'),
                  onPressed: () async {
                    final code = await Navigator.push<String>(
                      context,
                      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
                    );
                    if (code != null && code.isNotEmpty) {
                      setState(() => _barcodeCtrl.text = code);
                    }
                  },
                ),
              ]),
              const SizedBox(height: 32),

              // Save button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF185FA5),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _saving
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(
                      _isEdit
                          ? context.tr('prod_update_btn')
                          : context.tr('prod_save_btn'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: const TextStyle(fontSize: 13, color: Colors.grey)),
  );

  Widget _field(String label, TextEditingController ctrl,
      {String hint = '', TextInputType type = TextInputType.text, String? Function(String?)? validator}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        TextFormField(
          controller: ctrl,
          keyboardType: type,
          validator: validator,
          decoration: _inputDeco(hint),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  InputDecoration _inputDeco(String hint) => InputDecoration(
    hintText: hint,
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
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );
}