// ─────────────────────────────────────────────────────────────────────────────
// lib/core/security/mpin_service.dart
//
// MPIN storage (bug #11). The PIN is no longer kept in plaintext in
// SharedPreferences. We store a random per-install SALT and a PBKDF2-HMAC-SHA256
// hash of (salt + pin); verifying recomputes the hash and compares.
//
// Why PBKDF2 and not a plain SHA-256: a 4-digit PIN has only 10 000 values, so
// any fast hash is trivially brute-forced. PBKDF2 with a high iteration count
// makes each guess expensive, and the random salt defeats precomputed/rainbow
// tables and makes two shops' identical PINs hash differently. This uses the
// `cryptography` package already in pubspec (pure Dart — no new native plugin).
//
// NOTE: this stops the PIN being *readable* and rainbow-table-able from prefs.
// For hardware-backed protection you can later move the hash into
// flutter_secure_storage; the API below would not change.
//
// Legacy migration: if an old plaintext 'mpin' key exists (from before this
// change) and no hash is stored yet, verify() accepts a correct plaintext match
// once and transparently upgrades it to a salted hash, then deletes the
// plaintext. So existing installs keep working without a reset.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MpinService {
  MpinService._();
  static final MpinService instance = MpinService._();

  static const _kHash = 'mpin_hash';
  static const _kSalt = 'mpin_salt';
  static const _kLegacyPlain = 'mpin'; // old plaintext key

  static const int _iterations = 20000;
  static const int _bits = 256;

  final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: _iterations,
    bits: _bits,
  );

  /// True once an MPIN (hashed or legacy plaintext) has been set.
  Future<bool> isSet() async {
    final p = await SharedPreferences.getInstance();
    return p.containsKey(_kHash) || p.containsKey(_kLegacyPlain);
  }

  /// Hash and store a new PIN (used on setup / change / reset).
  Future<void> setPin(String pin) async {
    final p = await SharedPreferences.getInstance();
    final salt = _randomSalt();
    final hash = await _hash(pin, salt);
    await p.setString(_kSalt, base64Encode(salt));
    await p.setString(_kHash, hash);
    await p.remove(_kLegacyPlain); // never keep plaintext around
  }

  /// Verify an entered PIN. Handles legacy plaintext by upgrading on success.
  Future<bool> verifyPin(String pin) async {
    final p = await SharedPreferences.getInstance();

    final storedHash = p.getString(_kHash);
    final storedSalt = p.getString(_kSalt);
    if (storedHash != null && storedSalt != null) {
      final hash = await _hash(pin, base64Decode(storedSalt));
      return _constantTimeEquals(hash, storedHash);
    }

    // Legacy path: plaintext PIN from before hashing existed.
    final legacy = p.getString(_kLegacyPlain);
    if (legacy != null) {
      if (pin == legacy) {
        await setPin(pin); // upgrade to salted hash, drops plaintext
        return true;
      }
      return false;
    }

    return false; // nothing set
  }

  /// Clear the MPIN (used by "forgot PIN" reset).
  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kHash);
    await p.remove(_kSalt);
    await p.remove(_kLegacyPlain);
  }

  Future<String> _hash(String pin, List<int> salt) async {
    final key = await _pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: salt,
    );
    final bytes = await key.extractBytes();
    return base64Encode(bytes);
  }

  List<int> _randomSalt() {
    final r = Random.secure();
    return List<int>.generate(16, (_) => r.nextInt(256));
  }

  // Length-constant comparison to avoid leaking info via timing.
  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
