// ─────────────────────────────────────────────────────────────────────────────
// lib/features/settings/screens/license_screen.dart
//
// Public view: status + the single ₹2,999/year plan with a Pay QR (the shopkeeper
// scans to pay you), PLUS the Option A activation panel:
//   • shows this phone's INSTALL ID (intern reads it to the owner)
//   • a field to paste the SIGNED activation code the owner sends back
//
// The intern can NO LONGER self-activate: there is no admin button that grants a
// subscription. The only way to activate is a code minted by the owner's private
// key (see license_codes.dart + billeasy_code_generator.html). Every code request
// is therefore one shop in the owner's log.
//
// NOTE: kAdminActivationCode is kept ONLY because profile_screen's "reset all
// data" gate still references it. It no longer activates the subscription.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../core/license/license_service.dart';
import '../widgets/subscription_pay_card.dart';

// Still used by the Profile "reset all data" gate. Keep non-guessable.
const String kAdminActivationCode = 'BE-MYBABY-QT';

class LicenseScreen extends StatefulWidget {
  const LicenseScreen({super.key});

  @override
  State<LicenseScreen> createState() => _LicenseScreenState();
}

class _LicenseScreenState extends State<LicenseScreen> {
  final _svc = LicenseService.instance;
  final _codeCtrl = TextEditingController();
  LicenseInfo? _info;
  String _installId = '…';
  bool _activating = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final info = await _svc.check();
    final id = await _svc.installId();
    if (mounted) {
      setState(() {
        _info = info;
        _installId = id;
      });
    }
  }

  Future<void> _activateFromCode() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      _snack('Paste the activation code first');
      return;
    }
    setState(() => _activating = true);
    final result = await _svc.activateWithCode(code);
    setState(() => _activating = false);

    switch (result) {
      case ActivationResult.success:
        _codeCtrl.clear();
        await _refresh();
        _snack('Activated ✓');
        break;
      case ActivationResult.alreadyUsed:
        _snack('This code was already used.');
        break;
      case ActivationResult.invalid:
        _snack('Invalid code. Check it matches this phone’s Install ID '
            'and was copied in full.');
        break;
    }
  }

  void _copyInstallId() {
    Clipboard.setData(ClipboardData(text: _installId));
    _snack('Install ID copied');
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  // ── ui ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      appBar: AppBar(title: const Text('Subscription')),
      body: info == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _statusCard(info),
          const SizedBox(height: 16),

          // Single plan + Pay QR — shown to the shopkeeper.
          const SubscriptionPayCard(),
          const SizedBox(height: 20),

          _activationPanel(info),
        ],
      ),
    );
  }

  Widget _activationPanel(LicenseInfo info) {
    final isActive = info.status == LicenseStatus.active;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Activate this app',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 6),
          Text(
            isActive
                ? 'Already active. To extend, share the Install ID below and '
                'paste the new code.'
                : 'After payment, share this Install ID. You’ll get a code to '
                'paste below.',
            style: const TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 16),

          // Install ID
          const Text('Install ID',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 4),
          InkWell(
            onTap: _copyInstallId,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFD9E2EC)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _installId,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      color: Color(0xFF185FA5),
                    ),
                  ),
                  const Icon(Icons.copy_rounded,
                      size: 20, color: Color(0xFF185FA5)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Code paste
          const Text('Activation code',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 4),
          TextField(
            controller: _codeCtrl,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: 'Paste the code here (starts with BE1.)',
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10)),
              suffixIcon: IconButton(
                tooltip: 'Paste',
                icon: const Icon(Icons.content_paste_rounded),
                onPressed: () async {
                  final data = await Clipboard.getData('text/plain');
                  if (data?.text != null) {
                    _codeCtrl.text = data!.text!.trim();
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _activating ? null : _activateFromCode,
              icon: _activating
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
                  : const Icon(Icons.check_circle_outline),
              label: Text(_activating ? 'Activating…' : 'Activate'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusCard(LicenseInfo info) {
    late final String label;
    late final Color color;
    switch (info.status) {
      case LicenseStatus.notActivated:
        label = 'Not activated';
        color = const Color(0xFF185FA5);
        break;
      case LicenseStatus.active:
        label = 'Active';
        color = const Color(0xFF1D9E75);
        break;
      case LicenseStatus.grace:
        label = 'In grace period';
        color = const Color(0xFF8A5A00);
        break;
      case LicenseStatus.locked:
        label = 'Expired (locked)';
        color = const Color(0xFF712B13);
        break;
    }
    final df = DateFormat('dd MMM yyyy');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20)),
                child: Text(label,
                    style: TextStyle(
                        color: color, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _row('Plan', (info.plan ?? '—').toUpperCase()),
          _row('Paid until',
              info.paidUntil == null ? '—' : df.format(info.paidUntil!)),
          if (info.status == LicenseStatus.active)
            _row('Days left', '${info.daysLeft}'),
          if (info.status == LicenseStatus.grace)
            _row('Grace ends', df.format(info.graceEndsOn!)),
        ],
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(k, style: const TextStyle(color: Colors.grey)),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}