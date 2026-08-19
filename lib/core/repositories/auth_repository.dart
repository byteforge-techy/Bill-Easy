// ─────────────────────────────────────────────────────────────────────────
// lib/core/repositories/auth_repository.dart
// Phase 2: Supabase Auth (phone OTP).
//
// This is the real replacement for the previously-unimplemented login_screen
// /otp_screen stubs. Two responsibilities:
//
//   1. sendOtp / verifyOtp — thin wrappers around supabase_flutter's phone
//      auth. Requires the SMS provider configured in the Supabase dashboard
//      (Twilio etc.) — see supabase/README.md.
//
//   2. ensureCloudShop() — on first successful login, creates the
//      organizations + shops + shop_staff rows in Supabase, mapping the
//      existing local `business_type` (already collected by
//      shop_setup_screen.dart) to the new `shop_type` column. This is
//      idempotent (tracked via a local 'supabase_shop_id' pref) and
//      deliberately soft-fails: cloud shop creation must never block the
//      offline-first local onboarding flow. If it fails here, Phase 3's
//      sync engine is the natural place to retry it later.
// ─────────────────────────────────────────────────────────────────────────

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../supabase/supabase_bootstrap.dart';

class AuthRepository {
  AuthRepository._internal();
  static final AuthRepository instance = AuthRepository._internal();

  SupabaseClient get _client => Supabase.instance.client;

  /// True only if Supabase is initialized AND there's a live session.
  /// Deliberately false (not an error) if Supabase isn't configured at all
  /// — see app_router.dart, which only enforces the auth gate when
  /// SupabaseBootstrap.isConfigured is true.
  bool get hasSession =>
      SupabaseBootstrap.isInitialized && _client.auth.currentSession != null;

  /// Sends an OTP to a 10-digit Indian mobile number (adds +91 automatically
  /// if not already present).
  Future<void> sendOtp(String mobile) async {
    await _client.auth.signInWithOtp(phone: _toE164(mobile));
  }

  Future<void> verifyOtp({required String mobile, required String code}) async {
    await _client.auth.verifyOTP(
      phone: _toE164(mobile),
      token: code,
      type: OtpType.sms,
    );
  }

  Future<void> signOut() async {
    if (SupabaseBootstrap.isInitialized) {
      await _client.auth.signOut();
    }
  }

  String _toE164(String mobile) {
    final digits = mobile.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) return '+91$digits';
    if (digits.startsWith('91') && digits.length == 12) return '+$digits';
    return digits.startsWith('+') ? mobile : '+$digits';
  }

  /// Creates organizations/shops/shop_staff rows for this shop on first
  /// login. Safe to call every time shop_setup_screen saves — it no-ops
  /// after the first successful run (checked via local pref, not a
  /// server round-trip, so it's cheap to call repeatedly).
  Future<void> ensureCloudShop({
    required String name,
    required String businessType,
    String? address,
    String? mobile,
    String? gstin,
  }) async {
    if (!hasSession) return;

    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getString('supabase_shop_id') ?? '').isNotEmpty) return;

    try {
      final userId = _client.auth.currentUser!.id;

      final org = await _client
          .from('organizations')
          .insert({'name': name, 'owner_user_id': userId})
          .select()
          .single();

      final shop = await _client
          .from('shops')
          .insert({
            'organization_id': org['id'],
            'name': name,
            'shop_type': _mapShopType(businessType),
            'address': address,
            'mobile': mobile,
            'gstin': gstin,
          })
          .select()
          .single();

      await _client.from('shop_staff').insert({
        'shop_id': shop['id'],
        'user_id': userId,
        'role': 'owner',
      });

      await prefs.setString('supabase_shop_id', shop['id'] as String);
      await prefs.setString('supabase_org_id', org['id'] as String);
    } catch (_) {
      // Swallow deliberately — see file header. Offline/unreachable
      // Supabase must never block local shop setup from completing.
    }
  }

  /// Maps the local business_type label (from shop_setup_screen.dart) to
  /// the shop_type column in Supabase. Keep in sync with the check
  /// constraint in supabase/migrations/0001_init_schema.sql and the
  /// 0004 migration that extends it (Phase 5).
  String _mapShopType(String businessType) {
    switch (businessType.toLowerCase()) {
      case 'kirana':
        return 'kirana';
      case 'fmcg':
        return 'fmcg';
      case 'mobile shop':
        return 'mobile';
      case 'electronics':
        return 'electronics';
      case 'restaurant':
        return 'restaurant';
      case 'medical':
        return 'medical';
      default:
        // Supermarket, Wholesale, Other, and anything unrecognized fall
        // back to 'general' — a plain product-billing shop with no
        // vertical-specific fields, same as before Phase 5.
        return 'general';
    }
  }
}
