import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/repositories/auth_repository.dart';
import '../../../core/security/mpin_service.dart';

class ShopSetupScreen extends StatefulWidget {
  const ShopSetupScreen({super.key});

  @override
  State<ShopSetupScreen> createState() => _ShopSetupScreenState();
}

class _ShopSetupScreenState extends State<ShopSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  String _businessType = 'Kirana';
  bool _saving = false;
  File? _logoFile;
  String? _existingLogoPath;

  // Phase 5: expanded from the original Kirana-centric set
  // (Kirana/Supermarket/Wholesale/Retail/Other) to the actual verticals the
  // app now supports. See AuthRepository._mapShopType() for how each maps
  // to the shop_type column in Supabase, and add_product_screen.dart /
  // restaurant_billing_screen.dart for how shop_type drives which UI shows.
  final _types = [
    'Kirana',
    'FMCG',
    'Mobile Shop',
    'Electronics',
    'Restaurant',
    'Medical',
    'Supermarket',
    'Wholesale',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _loadExisting();
  }

  Future<void> _loadExisting() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _nameCtrl.text = prefs.getString('shop_name') ?? '';
      _addressCtrl.text = prefs.getString('shop_address') ?? '';
      _mobileCtrl.text = prefs.getString('shop_mobile') ?? '';
      _gstinCtrl.text = prefs.getString('shop_gstin') ?? '';
      _businessType = prefs.getString('business_type') ?? 'Kirana';
      _existingLogoPath = prefs.getString('shop_logo');
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _mobileCtrl.dispose();
    _gstinCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (picked != null) {
      setState(() => _logoFile = File(picked.path));
    }
  }

  Future<String?> _saveLogo() async {
    if (_logoFile == null) return _existingLogoPath;
    final dir = await getApplicationDocumentsDirectory();
    final fileName = 'shop_logo${path.extension(_logoFile!.path)}';
    final saved = await _logoFile!.copy('${dir.path}/$fileName');
    return saved.path;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final logoPath = await _saveLogo();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('shop_name', _nameCtrl.text.trim());
    await prefs.setString('shop_address', _addressCtrl.text.trim());
    await prefs.setString('shop_mobile', _mobileCtrl.text.trim());
    await prefs.setString('shop_gstin', _gstinCtrl.text.trim());
    await prefs.setString('business_type', _businessType);
    if (logoPath != null) await prefs.setString('shop_logo', logoPath);

    // Mirrors this shop into Supabase (organizations/shops/shop_staff) on
    // first save after login. No-ops entirely if Supabase isn't configured
    // or there's no session (see AuthRepository.ensureCloudShop) — never
    // blocks local setup from completing either way.
    await AuthRepository.instance.ensureCloudShop(
      name: _nameCtrl.text.trim(),
      businessType: _businessType,
      address: _addressCtrl.text.trim(),
      mobile: _mobileCtrl.text.trim(),
      gstin: _gstinCtrl.text.trim(),
    );

    if (!mounted) return;

    // Check if MPIN already set
    final mpinSet = await MpinService.instance.isSet();
    context.go(!mpinSet ? '/mpin-setup' : '/');
  }

  @override
  Widget build(BuildContext context) {
    final displayLogo = _logoFile != null
        ? FileImage(_logoFile!)
        : (_existingLogoPath != null
        ? FileImage(File(_existingLogoPath!))
        : null) as ImageProvider?;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Setup your shop',
            style: TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Logo picker
                Center(
                  child: GestureDetector(
                    onTap: _pickLogo,
                    child: Stack(
                      children: [
                        Container(
                          width: 100, height: 100,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE6F1FB),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: const Color(0xFF185FA5).withOpacity(0.3),
                                width: 2),
                            image: displayLogo != null
                                ? DecorationImage(
                                image: displayLogo,
                                fit: BoxFit.cover)
                                : null,
                          ),
                          child: displayLogo == null
                              ? const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.store_rounded,
                                  color: Color(0xFF185FA5), size: 36),
                              SizedBox(height: 4),
                              Text('Add logo',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF185FA5))),
                            ],
                          )
                              : null,
                        ),
                        Positioned(
                          bottom: 0, right: 0,
                          child: Container(
                            width: 28, height: 28,
                            decoration: const BoxDecoration(
                              color: Color(0xFF185FA5),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.camera_alt,
                                color: Colors.white, size: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Center(
                  child: Text('Tap to add shop logo',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                ),
                const SizedBox(height: 24),

                // Shop name
                _label('Shop name *'),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: _inputDeco('e.g. Sharma General Store'),
                  validator: (v) =>
                  v == null || v.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 16),

                // Business type
                _label('Business type'),
                Wrap(
                  spacing: 8,
                  children: _types
                      .map((t) => ChoiceChip(
                    label: Text(t),
                    selected: _businessType == t,
                    onSelected: (_) =>
                        setState(() => _businessType = t),
                    selectedColor: const Color(0xFFE6F1FB),
                    labelStyle: TextStyle(
                      color: _businessType == t
                          ? const Color(0xFF185FA5)
                          : Colors.grey[700],
                      fontWeight: _businessType == t
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ))
                      .toList(),
                ),
                const SizedBox(height: 16),

                // Address
                _label('Shop address'),
                TextFormField(
                  controller: _addressCtrl,
                  maxLines: 2,
                  decoration: _inputDeco('Street, City, State'),
                ),
                const SizedBox(height: 16),

                // Mobile
                _label('Mobile number'),
                TextFormField(
                  controller: _mobileCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  decoration: _inputDeco('10-digit mobile number'),
                ),
                const SizedBox(height: 8),

                // GSTIN
                _label('GSTIN (optional)'),
                TextFormField(
                  controller: _gstinCtrl,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 15,
                  decoration: _inputDeco('e.g. 27AABCS1429B1Z1'),
                ),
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
                        ? const CircularProgressIndicator(
                        color: Colors.white)
                        : const Text('Save & continue →',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text,
        style:
        const TextStyle(fontSize: 13, color: Colors.grey)),
  );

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
    contentPadding:
    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );
}