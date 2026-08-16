// ─────────────────────────────────────────────────────────────────────────────
// lib/core/l10n/locale_controller.dart
//
// A tiny global controller for the app language. Default is English.
// The MaterialApp listens to this; calling setLocale() switches instantly
// and persists the choice.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kLangKey = 'app_lang';

/// Drives MaterialApp.locale. Default English.
final ValueNotifier<Locale> localeController = ValueNotifier(const Locale('en'));

/// Call once in main() before runApp.
Future<void> loadSavedLocale() async {
  final prefs = await SharedPreferences.getInstance();
  final code = prefs.getString(_kLangKey) ?? 'en';
  localeController.value = Locale(code);
}

/// Switch + persist the app language ('en' | 'hi' | 'gu').
Future<void> setLocale(String code) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_kLangKey, code);
  localeController.value = Locale(code);
}