// ─────────────────────────────────────────────────────────────────────────────
// lib/features/settings/screens/gst_settings_screen.dart
//
// Lets the shopkeeper set their GST registration type and GSTIN. Shows a live
// "what this does on your bills" preview so the choice is clear. Reachable from
// Profile, and ideally also from shop setup for new installs.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import '../../../core/gst/gst_settings.dart';

const _brand = Color(0xFF185FA5);
const _ink = Color(0xFF14223A);
const _muted = Color(0xFF6B7280);

class GstSettingsScreen extends StatefulWidget {
  const GstSettingsScreen({super.key});

  @override
  State<GstSettingsScreen> createState() => _GstSettingsScreenState();
}

class _GstSettingsScreenState extends State<GstSettingsScreen> {
  GstType _type = GstType.unregistered;
  final _gstinCtrl = TextEditingController();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await GstSettings.profile();
    setState(() {
      _type = p.type;
      _gstinCtrl.text = p.gstin;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _gstinCtrl.dispose();
    super.dispose();
  }

  bool get _needsGstin =>
      _type == GstType.regular || _type == GstType.composition;

  Future<void> _save() async {
    if (_needsGstin && _gstinCtrl.text.trim().isEmpty) {
      _snack('Please enter the GSTIN for this registration type.');
      return;
    }
    await GstSettings.save(type: _type, gstin: _gstinCtrl.text);
    if (!mounted) return;
    _snack('GST settings saved');
    Navigator.pop(context);
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final preview = GstProfile(_type, _gstinCtrl.text);
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(title: const Text('GST settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('How is this shop registered for GST?',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 12),
          _option(
            GstType.unregistered,
            'Unregistered',
            'Turnover below the GST limit. No GST on bills, no GSTIN.',
          ),
          _option(
            GstType.composition,
            'Composition scheme',
            'Registered, but cannot collect GST. Bills are a "Bill of Supply" '
                'with the required declaration.',
          ),
          _option(
            GstType.regular,
            'Regular',
            'Charges GST and shows CGST/SGST on a "Tax Invoice".',
          ),
          if (_needsGstin) ...[
            const SizedBox(height: 16),
            const Text('GSTIN',
                style: TextStyle(fontWeight: FontWeight.w600, color: _ink)),
            const SizedBox(height: 6),
            TextField(
              controller: _gstinCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                hintText: '15-digit GSTIN',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          const SizedBox(height: 20),
          _previewCard(preview),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                backgroundColor: _brand,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('Save GST settings'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _option(GstType value, String title, String subtitle) {
    final selected = _type == value;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: selected ? _brand : const Color(0xFFE6E9EE),
            width: selected ? 1.5 : 1),
      ),
      child: RadioListTile<GstType>(
        value: value,
        groupValue: _type,
        activeColor: _brand,
        onChanged: (v) => setState(() => _type = v!),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w600, color: _ink)),
        subtitle: Text(subtitle,
            style: const TextStyle(fontSize: 12.5, color: _muted)),
      ),
    );
  }

  Widget _previewCard(GstProfile p) {
    final lines = <String>[
      'Bill heading: "${p.invoiceTitle}"',
      p.chargesGst
          ? 'GST: charged and shown as CGST + SGST'
          : 'GST: not charged on bills',
      if (p.declaration != null) 'Prints: "${p.declaration}"',
      if (p.hasGstin) 'Shows GSTIN: ${p.gstin}',
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFE7F0FA),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('On this shop\'s bills',
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: _brand, fontSize: 13)),
          const SizedBox(height: 8),
          ...lines.map((l) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('•  ',
                    style: TextStyle(color: _brand, height: 1.3)),
                Expanded(
                    child: Text(l,
                        style: const TextStyle(
                            fontSize: 12.5, color: _ink, height: 1.3))),
              ],
            ),
          )),
        ],
      ),
    );
  }
}