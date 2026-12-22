// ─────────────────────────────────────────────────────────────────────────────
// lib/core/license/license_service.dart
//
// Subscription / license gate for BillEasy.
//
// Model (as agreed):
//   • No free trial. A fresh install is "not activated" and cannot create bills.
//   • Activation is now driven by a SIGNED activation code (Option A). The intern
//     can no longer self-activate: codes are minted by the owner's private key.
//     See license_codes.dart. The manual extend* methods remain for the owner's
//     own generator/testing, but the SHOP app activates only via activateWithCode.
//   • After paid-until passes there is a 5-day GRACE window (billing still works,
//     with a renewal banner). After grace, the app LOCKS new-bill creation only —
//     viewing and printing existing bills always keep working.
//
// Storage: SharedPreferences (consistent with shop/MPIN config).
// ─────────────────────────────────────────────────────────────────────────────

import 'package:shared_preferences/shared_preferences.dart';
import 'license_codes.dart';

enum LicenseStatus { notActivated, active, grace, locked }

class LicenseInfo {
  final LicenseStatus status;
  final String? plan; // e.g. 'basic' — free to define later
  final DateTime? paidUntil; // last paid day (inclusive)
  final DateTime? graceEndsOn; // first day fully locked
  final int daysLeft; // until paid-until end (negative once expired)
  final int graceDaysLeft; // days remaining in the grace window (0 if not in grace)

  const LicenseInfo({
    required this.status,
    this.plan,
    this.paidUntil,
    this.graceEndsOn,
    this.daysLeft = 0,
    this.graceDaysLeft = 0,
  });

  bool get canCreateBill =>
      status == LicenseStatus.active || status == LicenseStatus.grace;
  bool get needsActivation => status == LicenseStatus.notActivated;
  bool get isLocked => status == LicenseStatus.locked;
}

/// Result of trying to activate with a pasted code.
enum ActivationResult { success, invalid, alreadyUsed }

class LicenseService {
  LicenseService._();
  static final LicenseService instance = LicenseService._();

  /// Days of grace after paid-until before billing locks.
  static const int graceDays = 5;

  static const _kPlan = 'license_plan';
  static const _kPaidUntil = 'license_paid_until';
  static const _kActivatedAt = 'license_activated_at';
  static const _kLastSeen = 'license_last_seen';
  static const _kUsedNonces = 'license_used_nonces';
  static const _kSignedCode = 'license_signed_code';

  // ── Evaluate current status ───────────────────────────────────────────────

  Future<LicenseInfo> check() async {
    final prefs = await SharedPreferences.getInstance();

    // Anti-rollback: if the phone clock was turned BACK (to dodge expiry), don't
    // reward it — never let "now" go earlier than the latest time we've seen.
    final lastSeen = DateTime.tryParse(prefs.getString(_kLastSeen) ?? '');
    var now = DateTime.now();
    if (lastSeen != null && now.isBefore(lastSeen)) {
      now = lastSeen;
    }
    final newLastSeen =
    (lastSeen == null || now.isAfter(lastSeen)) ? now : lastSeen;
    await prefs.setString(_kLastSeen, newLastSeen.toIso8601String());

    // Hardening (bug #9): if this install was activated with a SIGNED code,
    // re-verify that code on every check and take paid-until from the verified
    // payload — NOT from the plaintext pref. So editing 'license_paid_until' on
    // a rooted phone has no effect; a tampered/removed code reads as locked.
    // Admin/testing activations (no signed code) still use the plaintext pref.
    final signed = prefs.getString(_kSignedCode);
    var plan = prefs.getString(_kPlan);
    DateTime? paidUntil;

    if (signed != null && signed.isNotEmpty) {
      final id = await LicenseCodes.installId();
      final payload = await LicenseCodes.verify(signed, id);
      if (payload == null) {
        // Code present but no longer valid for this install → treat as expired.
        return LicenseInfo(
          status: LicenseStatus.locked,
          plan: plan,
          paidUntil: DateTime.tryParse(prefs.getString(_kPaidUntil) ?? ''),
        );
      }
      paidUntil = payload.paidUntil;
      plan = payload.plan;
    } else {
      final paidStr = prefs.getString(_kPaidUntil);
      paidUntil = paidStr == null ? null : DateTime.tryParse(paidStr);
    }

    if (paidUntil == null) {
      return const LicenseInfo(status: LicenseStatus.notActivated);
    }

    // paid-until is inclusive of its whole day → expiry is the start of next day.
    final expiry = DateTime(paidUntil.year, paidUntil.month, paidUntil.day)
        .add(const Duration(days: 1));
    final graceEnd = expiry.add(const Duration(days: graceDays));

    final daysLeft = expiry.difference(now).inDays;

    if (now.isBefore(expiry)) {
      return LicenseInfo(
        status: LicenseStatus.active,
        plan: plan,
        paidUntil: paidUntil,
        graceEndsOn: graceEnd,
        daysLeft: daysLeft,
      );
    } else if (now.isBefore(graceEnd)) {
      return LicenseInfo(
        status: LicenseStatus.grace,
        plan: plan,
        paidUntil: paidUntil,
        graceEndsOn: graceEnd,
        daysLeft: daysLeft, // negative
        graceDaysLeft: graceEnd.difference(now).inDays,
      );
    } else {
      return LicenseInfo(
        status: LicenseStatus.locked,
        plan: plan,
        paidUntil: paidUntil,
        graceEndsOn: graceEnd,
        daysLeft: daysLeft,
      );
    }
  }

  Future<bool> canCreateBill() async => (await check()).canCreateBill;

  // ── Activation by signed code (Option A — the shop app's only way in) ──────

  /// Verifies a pasted code against the embedded public key, checks it was minted
  /// for THIS install, and that it hasn't been used before, then activates.
  /// Returns (result, optional message-friendly detail).
  Future<ActivationResult> activateWithCode(String code) async {
    final id = await LicenseCodes.installId();
    final payload = await LicenseCodes.verify(code, id);
    if (payload == null) return ActivationResult.invalid;

    final prefs = await SharedPreferences.getInstance();
    final used = prefs.getStringList(_kUsedNonces) ?? <String>[];
    if (payload.nonce.isNotEmpty && used.contains(payload.nonce)) {
      return ActivationResult.alreadyUsed;
    }

    await activate(plan: payload.plan, paidUntil: payload.paidUntil);
    // Persist the signed code so check() can re-verify it every time.
    await prefs.setString(_kSignedCode, code.trim());

    if (payload.nonce.isNotEmpty) {
      used.add(payload.nonce);
      await prefs.setStringList(_kUsedNonces, used);
    }
    return ActivationResult.success;
  }

  /// This install's ID — show it on the license screen so the owner can mint a
  /// code for this phone.
  Future<String> installId() => LicenseCodes.installId();

  // ── Activation / extension (used by the owner's generator + testing) ───────

  /// Activate or re-activate with an explicit paid-until date.
  Future<void> activate({required String plan, required DateTime paidUntil}) async {
    final prefs = await SharedPreferences.getInstance();
    // Drop any stored signed code by default: a manual/admin activation should
    // govern via the plaintext date. activateWithCode() re-sets the code right
    // after calling this, so signed activations stay signed.
    await prefs.remove(_kSignedCode);
    await prefs.setString(_kPlan, plan);
    await prefs.setString(_kPaidUntil, _dateOnly(paidUntil).toIso8601String());
    if (!prefs.containsKey(_kActivatedAt)) {
      await prefs.setString(_kActivatedAt, DateTime.now().toIso8601String());
    }
  }

  /// Extend from the later of (current paid-until, today) by [months].
  Future<void> extendMonths(int months, {String? plan}) async {
    final info = await check();
    final base = (info.paidUntil != null && info.paidUntil!.isAfter(DateTime.now()))
        ? info.paidUntil!
        : DateTime.now();
    final next = DateTime(base.year, base.month + months, base.day);
    await activate(plan: plan ?? info.plan ?? 'basic', paidUntil: next);
  }

  /// Extend by raw days (handy for testing / pro-rata).
  Future<void> extendDays(int days, {String? plan}) async {
    final info = await check();
    final base = (info.paidUntil != null && info.paidUntil!.isAfter(DateTime.now()))
        ? info.paidUntil!
        : DateTime.now();
    await activate(
        plan: plan ?? info.plan ?? 'basic',
        paidUntil: base.add(Duration(days: days)));
  }

  /// Wipe license state — for testing only.
  Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kPlan);
    await prefs.remove(_kPaidUntil);
    await prefs.remove(_kActivatedAt);
    await prefs.remove(_kSignedCode);
    // Keep _kLastSeen so rollback protection survives.
    // Keep _kUsedNonces so a reset can't recycle an old code.
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}