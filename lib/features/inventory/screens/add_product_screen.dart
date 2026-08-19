import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/repositories/inventory_repository.dart';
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

  // Phase 5: which vertical-specific section to show, driven by the shop's
  // business_type (set at onboarding — see shop_setup_screen.dart). Kept as
  // simple booleans rather than a bigger config system for this first pass.
  String _shopBusinessType = 'Kirana';
  bool get _isImeiVertical =>
      _shopBusinessType == 'Mobile Shop' || _shopBusinessType == 'Electronics';
  bool get _isFmcgVertical => _shopBusinessType == 'FMCG';

  bool _trackImei = false;
  final _imeiCtrl = TextEditingController(); // one per line
  final _warrantyCtrl = TextEditingController();

  bool _trackBatch = false;
  final _batchNoCtrl = TextEditingController();
  DateTime? _expiryDate;

  final _units = ['piece', 'kg', 'g', 'litre', 'ml', 'box', 'dozen', 'pack'];
  final _categories = ['General', 'Grocery', 'Dairy', 'Beverages', 'Snacks', 'Personal Care', 'Household', 'Other'];
  final _gstRates = [0.0, 5.0, 12.0, 18.0, 28.0];

  @override
  void initState() {
    super.initState();
    _loadShopType();
    if (_isEdit) _prefill();
  }

  Future<void> _loadShopType() async {
    final prefs = await SharedPreferences.getInstance();
    final type = prefs.getString('business_type') ?? 'Kirana';
    if (mounted) setState(() => _shopBusinessType = type);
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
    _imeiCtrl.dispose(); _warrantyCtrl.dispose(); _batchNoCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final customAttributes = <String, dynamic>{};
    if (_isImeiVertical && _trackImei) customAttributes['imei_tracked'] = true;
    if (_isFmcgVertical && _trackBatch) customAttributes['batch_tracked'] = true;

    final productId = await InventoryRepository.instance.saveProduct(
      id: _isEdit ? (widget.product as Map)['id'] : null,
      name: _nameCtrl.text.trim(),
      hsnCode: _hsnCtrl.text.trim(),
      category: _category,
      unit: _unit,
      sellingPrice: double.tryParse(_sellingCtrl.text) ?? 0,
      purchasePrice: double.tryParse(_purchaseCtrl.text),
      mrp: double.tryParse(_mrpCtrl.text),
      gstRate: _gstRate,
      stock: int.tryParse(_stockCtrl.text) ?? 0,
      lowStockAlert: int.tryParse(_alertCtrl.text) ?? 5,
      barcode: _barcodeCtrl.text.trim(),
      customAttributes: customAttributes.isEmpty ? null : customAttributes,
    );

    // Phase 5: for a NEW product only — editing an existing IMEI/batch
    // product doesn't re-add units/batches here (that's a follow-up: a
    // dedicated "add stock" flow per product, not the same-name-collision
    // risk of re-running this on every edit).
    if (!_isEdit) {
      if (_isImeiVertical && _trackImei && _imeiCtrl.text.trim().isNotEmpty) {
        final identifiers = _imeiCtrl.text
            .split(RegExp(r'[\n,]'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty);
        final warranty = int.tryParse(_warrantyCtrl.text);
        for (final id in identifiers) {
          await InventoryRepository.instance.addProductUnit(
            productId: productId,
            identifier: id,
            warrantyMonths: warranty,
          );
        }
      }
      if (_isFmcgVertical && _trackBatch && _batchNoCtrl.text.trim().isNotEmpty) {
        await InventoryRepository.instance.addProductBatch(
          productId: productId,
          batchNo: _batchNoCtrl.text.trim(),
          expiryDate: _expiryDate?.toIso8601String(),
          qty: double.tryParse(_stockCtrl.text) ?? 0,
        );
      }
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

    await InventoryRepository.instance
        .deactivateProduct((widget.product as Map)['id']);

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
              const SizedBox(height: 20),

              // Phase 5: vertical-specific sections, shown only for the
              // shop's business type (loaded from onboarding).
              if (_isImeiVertical) ...[
                _section('IMEI / Serial tracking'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Track IMEI/Serial numbers',
                      style: TextStyle(fontSize: 14)),
                  subtitle: const Text(
                      'Each unit sold can be picked by IMEI at billing time',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                  value: _trackImei,
                  onChanged: (v) => setState(() => _trackImei = v),
                  activeColor: const Color(0xFF185FA5),
                ),
                if (_trackImei) ...[
                  const SizedBox(height: 8),
                  _label('IMEI / Serial numbers (one per line, or comma-separated)'),
                  TextFormField(
                    controller: _imeiCtrl,
                    maxLines: 4,
                    decoration: _inputDeco('e.g. 359123456789012'),
                  ),
                  const SizedBox(height: 12),
                  _field('Warranty (months)', _warrantyCtrl,
                      hint: 'e.g. 12', type: TextInputType.number),
                ],
                const SizedBox(height: 12),
              ],

              if (_isFmcgVertical) ...[
                _section('Batch & expiry tracking'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Track batch & expiry date',
                      style: TextStyle(fontSize: 14)),
                  subtitle: const Text(
                      'Get alerts before stock expires; oldest batch sold first',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                  value: _trackBatch,
                  onChanged: (v) => setState(() => _trackBatch = v),
                  activeColor: const Color(0xFF185FA5),
                ),
                if (_trackBatch) ...[
                  const SizedBox(height: 8),
                  _field('Batch number', _batchNoCtrl, hint: 'e.g. B2026-08'),
                  const SizedBox(height: 12),
                  _label('Expiry date'),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now().add(const Duration(days: 180)),
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                      );
                      if (picked != null) setState(() => _expiryDate = picked);
                    },
                    child: InputDecorator(
                      decoration: _inputDeco('Select expiry date'),
                      child: Text(
                        _expiryDate == null
                            ? ''
                            : '${_expiryDate!.day}/${_expiryDate!.month}/${_expiryDate!.year}',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],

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