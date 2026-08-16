// ─────────────────────────────────────────────────────────────────────────────
// lib/features/settings/screens/language_screen.dart
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import '../../../core/l10n/locale_controller.dart';
import '../../../core/l10n/app_localizations.dart';

const _brand = Color(0xFF185FA5);

class LanguageScreen extends StatefulWidget {
  const LanguageScreen({super.key});

  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  // code, native name (always shown in its own script), english label
  static const _langs = [
    ['en', 'English', 'English'],
    ['hi', 'हिन्दी', 'Hindi'],
    ['gu', 'ગુજરાતી', 'Gujarati'],
  ];

  @override
  Widget build(BuildContext context) {
    final current = localeController.value.languageCode;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: Text(context.tr('lang_title')),
        backgroundColor: const Color(0xFFF4F6F8),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text(context.tr('lang_choose'),
                style: const TextStyle(color: Color(0xFF6B7280))),
          ),
          Container(
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                for (var i = 0; i < _langs.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 16),
                  ListTile(
                    title: Text(_langs[i][1],
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    subtitle: Text(_langs[i][2]),
                    trailing: current == _langs[i][0]
                        ? const Icon(Icons.check_circle, color: _brand)
                        : const Icon(Icons.circle_outlined,
                        color: Color(0xFFCBD5E1)),
                    onTap: () async {
                      await setLocale(_langs[i][0]);
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'You can change the language anytime from here.',
              style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
            ),
          ),
        ],
      ),
    );
  }
}