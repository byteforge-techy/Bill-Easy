// ─────────────────────────────────────────────────────────────────────────────
// lib/core/license/license_banner.dart
//
// A status banner for the dashboard. Shows nothing when the plan is healthy
// (more than 7 days left); otherwise nudges activation / renewal and routes to
// the License screen. Drop `const LicenseBanner()` at the top of the dashboard.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'license_service.dart';

class LicenseBanner extends StatefulWidget {
  const LicenseBanner({super.key});

  @override
  State<LicenseBanner> createState() => _LicenseBannerState();
}

class _LicenseBannerState extends State<LicenseBanner> {
  LicenseInfo? _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final info = await LicenseService.instance.check();
    if (mounted) setState(() => _info = info);
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info == null) return const SizedBox.shrink();

    // Healthy and not near expiry → no banner.
    if (info.status == LicenseStatus.active && info.daysLeft > 7) {
      return const SizedBox.shrink();
    }

    late final Color bg, fg;
    late final IconData icon;
    late final String title, action;

    switch (info.status) {
      case LicenseStatus.notActivated:
        bg = const Color(0xFFE7F0FA);
        fg = const Color(0xFF185FA5);
        icon = Icons.lock_open_outlined;
        title = 'Activate your subscription to start billing.';
        action = 'Activate';
        break;
      case LicenseStatus.active: // ≤7 days left
        bg = const Color(0xFFFAEEDA);
        fg = const Color(0xFF8A5A00);
        icon = Icons.schedule;
        title = info.daysLeft <= 0
            ? 'Your plan expires today.'
            : 'Your plan expires in ${info.daysLeft} day(s).';
        action = 'Renew';
        break;
      case LicenseStatus.grace:
        bg = const Color(0xFFFAEEDA);
        fg = const Color(0xFF8A5A00);
        icon = Icons.warning_amber_rounded;
        title =
        'Plan expired. ${info.graceDaysLeft} day(s) left before billing locks.';
        action = 'Renew';
        break;
      case LicenseStatus.locked:
        bg = const Color(0xFFFAECE7);
        fg = const Color(0xFF712B13);
        icon = Icons.lock_outline;
        title = 'Subscription expired. Renew to create new bills.';
        action = 'Renew';
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: fg, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(title,
                style: TextStyle(
                    color: fg, fontSize: 13, fontWeight: FontWeight.w500)),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () async {
              await context.push('/license');
              _load(); // refresh after returning
            },
            style: TextButton.styleFrom(
              foregroundColor: fg,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 0),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(action,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}