// ─────────────────────────────────────────────────────────────────────────
// lib/core/supabase/supabase_bootstrap.dart
// Phase 1: Supabase foundation.
//
// Credentials are read from --dart-define, NOT hardcoded and NOT committed:
//
//   flutter run \
//     --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
//     --dart-define=SUPABASE_ANON_KEY=your-anon-key
//
// The anon key is safe to ship in a client build (Row Level Security, not
// key secrecy, is what protects the data — see the 0002 migration). It is
// still passed via --dart-define rather than hardcoded so different builds
// (dev/staging/prod Supabase projects) don't require code changes.
//
// IMPORTANT: this only initializes the client. Nothing in the app calls it
// yet — no screen reads/writes to Supabase as of this phase. That's Phase 3
// (outbox sync), which hangs off the BillingRepository/CustomerRepository/
// InventoryRepository classes added in Phase 0, not off raw screen code.
//
// If credentials aren't provided (e.g. local dev before the project exists,
// or CI builds), initialization is skipped entirely and the app continues
// to work exactly as it does today — fully offline, SQLite-only. This is
// deliberate: Supabase must never be a hard dependency for billing to work.
// ─────────────────────────────────────────────────────────────────────────

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseBootstrap {
  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool _initialized = false;

  static bool get isConfigured => _url.isNotEmpty && _anonKey.isNotEmpty;
  static bool get isInitialized => _initialized;

  /// Call once from main() before runApp(). Safe to call even when
  /// SUPABASE_URL / SUPABASE_ANON_KEY aren't set — it just no-ops.
  static Future<void> init() async {
    if (!isConfigured) {
      if (kDebugMode) {
        debugPrint(
          'SupabaseBootstrap: SUPABASE_URL/SUPABASE_ANON_KEY not set — '
          'running fully offline, Supabase sync disabled.',
        );
      }
      return;
    }

    try {
      await Supabase.initialize(url: _url, anonKey: _anonKey);
      _initialized = true;
    } catch (e) {
      // Never let a Supabase init failure block app startup — billing must
      // keep working offline regardless of backend/network state.
      if (kDebugMode) {
        debugPrint('SupabaseBootstrap: init failed, continuing offline: $e');
      }
    }
  }

  static SupabaseClient? get clientOrNull =>
      _initialized ? Supabase.instance.client : null;
}
