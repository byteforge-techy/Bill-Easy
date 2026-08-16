// ─────────────────────────────────────────────────────────────────────────────
// lib/core/gst/gst_settings.dart
//
// Per-shop GST profile. Each kirana shop sets its own registration type; every
// billing and invoice decision reads from here.
//
//   • unregistered  → below threshold; charges NO GST; plain "Invoice".
//   • composition   → registered, but legally CANNOT collect GST; issues a
//                     "Bill of Supply" and must print a declaration line.
//   • regular       → charges GST and shows CGST/SGST (or IGST across states).
//
// Stored in SharedPreferences alongside the rest of the shop config.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:shared_preferences/shared_preferences.dart';

enum GstType { unregistered, composition, regular }

/// A resolved, ready-to-use GST profile for the shop.
class GstProfile {
  final GstType type;
  final String gstin;
  const GstProfile(this.type, this.gstin);

  /// Only a Regular dealer adds and shows tax on the bill.
  bool get chargesGst => type == GstType.regular;
  bool get showsTaxBreakup => type == GstType.regular;
  bool get hasGstin => gstin.trim().isNotEmpty;

  /// Title that must appear on the printed/PDF bill.
  String get invoiceTitle {
    if (type == GstType.regular) return 'Tax Invoice';
    if (type == GstType.composition) return 'Bill of Supply';
    return 'Invoice';
  }

  /// Mandatory declaration for composition dealers (null otherwise).
  String? get declaration {
    if (type == GstType.composition) {
      return 'Composition taxable person, not eligible to collect tax on supplies';
    }
    return null;
  }

  /// First two digits of GSTIN = state code (used later for IGST vs CGST/SGST).
  String? get stateCode {
    final g = gstin.trim();
    return g.length >= 2 ? g.substring(0, 2) : null;
  }

  /// Short human label for settings / summaries.
  String get label {
    if (type == GstType.regular) return 'Regular — charges GST';
    if (type == GstType.composition) return 'Composition — no GST on bills';
    return 'Unregistered — no GST';
  }
}

class GstSettings {
  static const _kType = 'shop_gst_type';
  static const _kGstin = 'shop_gstin'; // reuses the existing shop config key

  /// Resolve the current profile (with backward-compat for older installs).
  static Future<GstProfile> profile() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kType);
    final gstin = p.getString(_kGstin) ?? '';

    GstType type;
    if (raw == 'regular') {
      type = GstType.regular;
    } else if (raw == 'composition') {
      type = GstType.composition;
    } else if (raw == 'unregistered') {
      type = GstType.unregistered;
    } else {
      // Not set yet (existing shop): if they already entered a GSTIN, assume
      // Regular; otherwise Unregistered. They can correct it in settings.
      type = gstin.trim().isNotEmpty ? GstType.regular : GstType.unregistered;
    }
    return GstProfile(type, gstin);
  }

  static Future<void> save({required GstType type, String gstin = ''}) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kType, type.name);
    // Unregistered shops have no GSTIN; Regular & Composition keep theirs.
    if (type == GstType.unregistered) {
      await p.setString(_kGstin, '');
    } else {
      await p.setString(_kGstin, gstin.trim());
    }
  }
}