// ─────────────────────────────────────────────────────────────────────────────
// lib/core/upi/upi_qr.dart
//
// UPI "scan to pay" — completely free and account-less. A UPI QR is just a
// upi://pay?... string; any UPI app scans it and pays the shopkeeper's own UPI
// ID directly (no gateway, no fee). The bill amount is embedded so the customer
// can't mistype it.
//
// On-screen QR uses qr_flutter (add to pubspec). The PDF QR is rendered by the
// `pdf` package itself (see bill_success wiring) and reuses buildUpiUri() here.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _brand = Color(0xFF185FA5);

/// Builds a UPI deep link. Example:
///   upi://pay?pa=shop@okhdfc&pn=Gogaji%20Kirana&am=540.00&cu=INR&tn=INV-0042
String buildUpiUri({
  required String upi,
  required String name,
  double? amount,
  String? note,
}) {
  final params = <String, String>{
    'pa': upi.trim(),
    'pn': name,
    'cu': 'INR',
    if (amount != null) 'am': amount.toStringAsFixed(2),
    if (note != null && note.trim().isNotEmpty) 'tn': note.trim(),
  };
  final query = params.entries
      .map((e) => '${e.key}=${Uri.encodeComponent(e.value)}')
      .join('&');
  return 'upi://pay?$query';
}

/// Loads the shop's UPI ID, prompting for it the first time, then shows the QR.
Future<void> showUpiQrSheet(
    BuildContext context, {
      required double amount,
      String? note,
    }) async {
  final prefs = await SharedPreferences.getInstance();
  var upi = prefs.getString('shop_upi') ?? '';
  final name = prefs.getString('shop_name') ?? 'Shop';

  if (upi.trim().isEmpty) {
    final entered = await _askUpiId(context);
    if (entered == null || entered.trim().isEmpty) return;
    upi = entered.trim();
    await prefs.setString('shop_upi', upi);
  }
  if (!context.mounted) return;

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (sheetCtx) {
      return StatefulBuilder(builder: (sheetCtx, setSheet) {
        final uri = buildUpiUri(upi: upi, name: name, amount: amount, note: note);
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Scan to pay ₹${amount.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700, color: _brand)),
              const SizedBox(height: 4),
              const Text('Pay with any UPI app (GPay, PhonePe, Paytm)',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFFE6E9EE)),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: QrImageView(
                  data: uri,
                  version: QrVersions.auto,
                  size: 220,
                ),
              ),
              const SizedBox(height: 14),
              Text(upi,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, color: Color(0xFF14223A))),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () async {
                  final entered = await _askUpiId(sheetCtx, current: upi);
                  if (entered != null && entered.trim().isNotEmpty) {
                    upi = entered.trim();
                    await prefs.setString('shop_upi', upi);
                    setSheet(() {});
                  }
                },
                child: const Text('Change UPI ID'),
              ),
            ],
          ),
        );
      });
    },
  );
}

Future<String?> _askUpiId(BuildContext context, {String current = ''}) {
  final ctrl = TextEditingController(text: current);
  return showDialog<String>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: const Text('Your UPI ID'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Payments go straight to your bank.',
              style: TextStyle(fontSize: 12.5, color: Colors.grey)),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'e.g. shopname@okhdfcbank',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _brand),
          onPressed: () {
            final v = ctrl.text.trim();
            if (!v.contains('@')) {
              ScaffoldMessenger.of(dialogCtx).showSnackBar(const SnackBar(
                  content: Text('Enter a valid UPI ID (name@bank)')));
              return;
            }
            Navigator.pop(dialogCtx, v);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}