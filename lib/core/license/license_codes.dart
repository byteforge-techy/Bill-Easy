// ─────────────────────────────────────────────────────────────────────────────
// lib/core/license/license_codes.dart
//
// Option A — offline activation by SIGNED code.
//
// The app holds ONLY the Ed25519 PUBLIC key (below). Activation codes are signed
// by the owner's PRIVATE key, which lives only in the owner's phone generator and
// is NEVER shipped in the APK. So an intern cannot forge codes even by
// decompiling the app. Each code is also bound to this install's Install ID, so a
// code issued for one shop's phone won't activate another.
//
// SETUP (one time):
//   1. Open billeasy_code_generator.html on YOUR phone.
//   2. Copy the "Public key" it shows and paste it into kActivationPublicKeyB64.
//   3. Build the APK. (Rebuild the APK whenever you rotate the key.)
//
// Requires:  cryptography: ^2.7.0   (pure Dart, no native dep — add to pubspec)
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ed25519 public key (base64url, no padding) from the generator. REPLACE THIS.
const String kActivationPublicKeyB64 = 'hbkRAnnFRU_z36F9d3_hEB4vDtIsLRvN-9CzD7htQ_g';

/// Parsed contents of a valid activation code.
class CodePayload {
  final String installId;
  final DateTime paidUntil;
  final String plan;
  final String nonce; // unique per code → used to block re-use
  const CodePayload(this.installId, this.paidUntil, this.plan, this.nonce);
}

class LicenseCodes {
  static const _kInstallId = 'install_id';

  /// Stable per-install ID, created once and remembered. Shown on the license
  /// screen; the owner needs it to mint a code for this phone.
  static Future<String> installId() async {
    final p = await SharedPreferences.getInstance();
    var id = p.getString(_kInstallId);
    if (id == null || id.isEmpty) {
      id = _genId();
      await p.setString(_kInstallId, id);
    }
    return id;
  }

  // Readable ID, no confusable chars (no I/O/0/1). ~12 chars → 3 groups of 4.
  static String _genId() {
    final r = Random.secure();
    const a = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    String grp() => List.generate(4, (_) => a[r.nextInt(a.length)]).join();
    return '${grp()}-${grp()}-${grp()}';
  }

  /// Verify a pasted code against the embedded public key AND this install.
  /// Returns the payload on success, or null if invalid / not for this phone.
  static Future<CodePayload?> verify(String rawCode, String installId) async {
    try {
      final code = rawCode.trim();
      final parts = code.split('.');
      if (parts.length != 3 || parts[0] != 'BE1') return null;

      final payloadB64 = parts[1];
      final sig = _b64urlDecode(parts[2]);
      final pub = _b64urlDecode(kActivationPublicKeyB64);
      if (pub.length != 32 || sig.length != 64) return null;

      // The signed message is the UTF-8 bytes of the base64url payload string.
      final message = utf8.encode(payloadB64);

      final algo = Ed25519();
      final ok = await algo.verify(
        message,
        signature: Signature(
          sig,
          publicKey: SimplePublicKey(pub, type: KeyPairType.ed25519),
        ),
      );
      if (!ok) return null;

      final json = jsonDecode(utf8.decode(_b64urlDecode(payloadB64)))
      as Map<String, dynamic>;

      final boundTo = (json['d'] as String?) ?? '';
      if (boundTo != installId) return null; // issued for a different phone

      final paidUntil = DateTime.parse(json['u'] as String);
      final plan = (json['p'] as String?) ?? 'basic';
      final nonce = (json['n'] as String?) ?? '';
      return CodePayload(boundTo, paidUntil, plan, nonce);
    } catch (_) {
      return null; // any malformed input → invalid
    }
  }

  static List<int> _b64urlDecode(String s) {
    final pad = (4 - s.length % 4) % 4;
    return base64Url.decode(s + ('=' * pad));
  }
}