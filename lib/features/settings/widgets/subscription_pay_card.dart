// ─────────────────────────────────────────────────────────────────────────────
// lib/features/settings/widgets/subscription_pay_card.dart
//
// "Pay ₹2,999" UPI QR for collecting the yearly subscription into YOUR account.
// Drop `const SubscriptionPayCard()` into license_screen.dart (above your
// existing activation-code field). Activation still happens via the admin code
// after you confirm the payment landed.
//
// ⚠️ EDIT the three constants below before shipping.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

// ── CONFIG (provided at build time, NOT committed) ───────────────────────────
// The UPI ID is injected via --dart-define so it never lives in the public repo:
//
//   flutter build apk --release \
//     --dart-define=BILLEASY_UPI_ID=yourvpa@okaxis \
//     --dart-define=BILLEASY_PAYEE_NAME=BillEasy
//
// For convenience you can keep a build.sh (gitignored) with that command.
// The fallback below is intentionally a dummy so a mis-built APK can't silently
// collect money into a real personal account.
const String kBillEasyUpiId =
    String.fromEnvironment('BILLEASY_UPI_ID', defaultValue: 'example@upi');
const String kBillEasyPayeeName =
    String.fromEnvironment('BILLEASY_PAYEE_NAME', defaultValue: 'BillEasy');
const double kSubscriptionAmount = 2999; // yearly price
// ─────────────────────────────────────────────────────────────────────────────

const _brand = Color(0xFF185FA5);
const _brandDeep = Color(0xFF0E3A66);
const _brass = Color(0xFFD79A22);
const _ink = Color(0xFF14223A);
const _muted = Color(0xFF6B7280);

class SubscriptionPayCard extends StatelessWidget {
  const SubscriptionPayCard({super.key});

  // upi://pay?pa=<vpa>&pn=<name>&am=<amount>&cu=INR&tn=<note>
  // VPA (pa) is NOT encoded (the @ must stay literal); name/note are encoded.
  String get _upiUri {
    final note = Uri.encodeComponent('BillEasy yearly subscription');
    final name = Uri.encodeComponent(kBillEasyPayeeName);
    final amt = kSubscriptionAmount.toStringAsFixed(2);
    return 'upi://pay?pa=$kBillEasyUpiId&pn=$name&am=$amt&cu=INR&tn=$note';
  }

  Future<void> _payInApp(BuildContext context) async {
    final uri = Uri.parse(_upiUri);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) {
        messenger.showSnackBar(const SnackBar(
            content: Text('No UPI app found. Scan the QR with GPay / PhonePe / Paytm.')));
      }
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not open a UPI app. Please scan the QR instead.')));
    }
  }

  void _copyUpiId(BuildContext context) {
    Clipboard.setData(const ClipboardData(text: kBillEasyUpiId));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('UPI ID copied')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final amount = kSubscriptionAmount.toStringAsFixed(0);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EDF3)),
        boxShadow: [
          BoxShadow(
            color: _brandDeep.withOpacity(0.06),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          // brass rule signature
          Positioned(
            top: 0,
            left: 22,
            right: 22,
            child: Container(
              height: 3,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: const LinearGradient(colors: [
                  Color(0x00D79A22), _brass, _brass, Color(0x00D79A22),
                ], stops: [0, 0.3, 0.7, 1]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: Column(
              children: [
                const Text('BILLEASY · YEARLY PLAN',
                    style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700,
                        color: _muted)),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('₹$amount',
                        style: const TextStyle(
                            fontFamily: 'SpaceGrotesk',
                            fontFamilyFallback: ['Roboto'],
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                            letterSpacing: -0.5)),
                    const SizedBox(width: 4),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text('/ year',
                          style: TextStyle(fontSize: 14, color: _muted)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // QR
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFEAD2A0)),
                  ),
                  child: QrImageView(
                    data: _upiUri,
                    version: QrVersions.auto,
                    size: 196,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square, color: _brandDeep),
                    dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: _ink),
                  ),
                ),
                const SizedBox(height: 10),
                const Text('Scan with any UPI app — GPay, PhonePe, Paytm',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: _muted)),
                const SizedBox(height: 12),

                // UPI ID chip (copyable)
                InkWell(
                  onTap: () => _copyUpiId(context),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F7FB),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE8EDF3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(kBillEasyUpiId,
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _ink)),
                        const SizedBox(width: 8),
                        const Icon(Icons.copy_rounded,
                            size: 15, color: _brand),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Pay button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: () => _payInApp(context),
                    icon: const Icon(Icons.account_balance_wallet_rounded,
                        size: 18),
                    label: Text('Pay ₹$amount in UPI app'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _brand,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      textStyle: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'After payment, your BillEasy representative will activate the app.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: _muted, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}