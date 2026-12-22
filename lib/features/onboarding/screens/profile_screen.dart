import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/security/mpin_service.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../settings/screens/license_screen.dart'; // for kAdminActivationCode

const _brand = Color(0xFF185FA5);
const _ink = Color(0xFF14223A);
const _muted = Color(0xFF6B7280);
const _canvas = Color(0xFFF4F6F8);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _shopName = '';
  String _mobile = '';
  String _address = '';
  String _gstin = '';
  String _businessType = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _shopName = prefs.getString('shop_name') ?? '';
      _mobile = prefs.getString('shop_mobile') ?? '';
      _address = prefs.getString('shop_address') ?? '';
      _gstin = prefs.getString('shop_gstin') ?? '';
      _businessType = prefs.getString('business_type') ?? '';
      _loading = false;
    });
  }

  Future<void> _clearData() async {
    // Reset is destructive — gate it behind the admin code so a shopkeeper
    // can't wipe their own khata by mistake. Only staff (with the code) can.
    final unlocked = await _promptAdminCode();
    if (!unlocked) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(context.tr('prof_reset_title')),
        content: Text(context.tr('prof_reset_msg')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(context.tr('common_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(context.tr('prof_reset_btn'),
                style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    // Wipe the SQLite data (children first for foreign keys).
    final db = await DbHelper.instance.db;
    await db.transaction((txn) async {
      for (final table in [
        'bill_items', 'payments', 'bills',
        'expenses', 'products', 'customers', 'shops',
      ]) {
        await txn.delete(table);
      }
      // reset auto-increment counters (table may not exist → ignore)
      try { await txn.delete('sqlite_sequence'); } catch (_) {}
    });

    // Wipe shop profile / MPIN / settings.
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    context.go('/setup');
  }

  /// Asks for the staff admin code. Returns true only if it matches.
  Future<bool> _promptAdminCode() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Enter admin code'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(hintText: 'Admin code'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(context.tr('common_cancel'))),
          FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogCtx, ctrl.text == kAdminActivationCode),
              child: const Text('Unlock')),
        ],
      ),
    );
    if (ok != true && ctrl.text.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Wrong code')));
    }
    return ok == true;
  }

  Future<void> _changeMpin() async {
    await MpinService.instance.clear();
    if (!mounted) return;
    context.push('/mpin-setup');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _canvas,
      appBar: AppBar(
        title: Text(context.tr('prof_title'),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: _canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          TextButton(
            onPressed: () async {
              await context.push('/setup');
              _load();
            },
            child: Text(context.tr('prof_edit')),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Shop identity header ──
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: _brand,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(Icons.store_rounded,
                        color: Colors.white, size: 32),
                  ),
                  const SizedBox(height: 10),
                  Text(_shopName.isEmpty ? context.tr('prof_my_shop') : _shopName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: _ink)),
                  if (_businessType.isNotEmpty)
                    Text(_businessType,
                        style: const TextStyle(
                            color: _muted, fontSize: 13)),
                  const SizedBox(height: 14),
                  if (_mobile.isNotEmpty)
                    _line(Icons.phone_outlined, _mobile),
                  if (_address.isNotEmpty)
                    _line(Icons.location_on_outlined, _address),
                  if (_gstin.isNotEmpty)
                    _line(Icons.receipt_outlined, 'GSTIN: $_gstin'),
                ],
              ),
            ),
            const SizedBox(height: 22),

            _SectionLabel(context.tr('prof_settings')),
            const SizedBox(height: 10),
            // ── Grid of action tiles ──
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.55,
              children: [
                _HubTile(
                  icon: Icons.print_outlined,
                  title: context.tr('prof_printer'),
                  subtitle: context.tr('prof_printer_sub'),
                  onTap: () => context.push('/printer'),
                ),
                _HubTile(
                  icon: Icons.workspace_premium_outlined,
                  title: context.tr('prof_subscription'),
                  subtitle: context.tr('prof_subscription_sub'),
                  onTap: () => context.push('/license'),
                ),
                _HubTile(
                  icon: Icons.receipt_long_outlined,
                  title: context.tr('prof_gst_settings'),
                  subtitle: context.tr('prof_gst_settings_sub'),
                  onTap: () => context.push('/gst-settings'),
                ),
                _HubTile(
                  icon: Icons.summarize_outlined,
                  title: context.tr('prof_gst_report'),
                  subtitle: context.tr('prof_gst_report_sub'),
                  onTap: () => context.push('/gst-report'),
                ),
                _HubTile(
                  icon: Icons.language_outlined,
                  title: context.tr('prof_language'),
                  subtitle: context.tr('prof_language_sub'),
                  onTap: () => context.push('/language'),
                ),
              ],
            ),
            const SizedBox(height: 22),

            _SectionLabel(context.tr('prof_account_data')),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  _row(Icons.lock_outline, context.tr('prof_change_mpin'),
                      null, _changeMpin),
                  const Divider(height: 1, indent: 52),
                  _row(Icons.info_outline, context.tr('prof_app_version'),
                      'v1.0.0', null),
                  const Divider(height: 1, indent: 52),
                  _row(Icons.storage_outlined, context.tr('prof_data_storage'),
                      context.tr('prof_data_local'), null),
                  const Divider(height: 1, indent: 52),
                  _row(Icons.delete_outline, context.tr('prof_reset'), null,
                      _clearData,
                      danger: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(IconData icon, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 14, color: _muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: _ink)),
        ),
      ],
    ),
  );

  Widget _row(IconData icon, String title, String? value,
      VoidCallback? onTap,
      {bool danger = false}) {
    final color = danger ? Colors.red : _ink;
    return ListTile(
      leading: Icon(icon, size: 21, color: danger ? Colors.red : _brand),
      title: Text(title,
          style: TextStyle(
              fontSize: 14, fontWeight: FontWeight.w500, color: color)),
      trailing: value != null
          ? Text(value, style: const TextStyle(fontSize: 12.5, color: _muted))
          : (onTap != null
          ? const Icon(Icons.chevron_right, color: Colors.grey)
          : null),
      onTap: onTap,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: Text(text.toUpperCase(),
        style: const TextStyle(
            fontSize: 11,
            letterSpacing: 0.8,
            fontWeight: FontWeight.w700,
            color: _muted)),
  );
}

class _HubTile extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const _HubTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFE6F1FB),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: _brand, size: 20),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _ink)),
                  const SizedBox(height: 1),
                  Text(subtitle,
                      style: const TextStyle(fontSize: 11.5, color: _muted)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}