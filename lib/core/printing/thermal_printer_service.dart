// ─────────────────────────────────────────────────────────────────────────────
// lib/core/printing/thermal_printer_service.dart
//
// Bluetooth ESC/POS thermal printing for 58mm receipt printers.
//
// Packages (add to pubspec — see THERMAL_PRINTING_SETUP.md):
//   print_bluetooth_thermal: ^1.1.0
//   esc_pos_utils_plus: ^2.0.4
//   permission_handler  (flutter pub add permission_handler)
//
// NOTE: print_bluetooth_thermal does NOT request the Android 12+ Bluetooth
// runtime permissions itself, so we request them via bt_permissions.dart before
// listing/connecting/printing. Without this the calls fail silently and the user
// has to enable Bluetooth permission by hand in Settings.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/cupertino.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../permissions/bt_permissions.dart';


/// A discovered/paired Bluetooth printer, simplified for the UI layer.
class PrinterDevice {
  final String name;
  final String mac;
  const PrinterDevice({required this.name, required this.mac});
}

class ThermalPrinterService {
  ThermalPrinterService._();
  static final ThermalPrinterService instance = ThermalPrinterService._();

  static const _prefMac = 'printer_mac';
  static const _prefName = 'printer_name';

  // ── Status ────────────────────────────────────────────────────────────────

  Future<bool> get isBluetoothOn => PrintBluetoothThermal.bluetoothEnabled;

  Future<bool> get isConnected => PrintBluetoothThermal.connectionStatus;



  /// Paired (bonded) Bluetooth devices. Pair the printer once in Android
  /// Settings; it then shows up here.
  Future<List<PrinterDevice>> pairedPrinters() async {
    // Prompt for Bluetooth permission (Android 12+) before listing — otherwise
    // this returns an empty list and looks like "no printers found".
    await ensureBluetoothPermissions();
    final r = await ensureBluetoothPermissions();
    debugPrint('BT granted=${r.granted} permanentlyDenied=${r.permanentlyDenied}');
    final list = await PrintBluetoothThermal.pairedBluetooths;
    return list
        .map((b) => PrinterDevice(
      name: b.name,
      mac: b.macAdress, // package spells it "macAdress" (one 'd')
    ))
        .toList();
  }


  // ── Saved printer (remember the shopkeeper's choice) ────────────────────────

  Future<PrinterDevice?> savedPrinter() async {
    final p = await SharedPreferences.getInstance();
    final mac = p.getString(_prefMac);
    if (mac == null || mac.isEmpty) return null;
    return PrinterDevice(name: p.getString(_prefName) ?? 'Printer', mac: mac);
  }

  Future<void> savePrinter(PrinterDevice d) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_prefMac, d.mac);
    await p.setString(_prefName, d.name);
  }

  Future<void> forgetPrinter() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_prefMac);
    await p.remove(_prefName);
  }

  // ── Connection ──────────────────────────────────────────────────────────────

  Future<bool> connect(String mac) async {
    if (await isConnected) return true;
    return PrintBluetoothThermal.connect(macPrinterAddress: mac);
  }

  Future<void> disconnect() => PrintBluetoothThermal.disconnect;

  // ── Public entry point ───────────────────────────────────────────────────────

  /// Connects to the saved printer (if needed) and prints the bill.
  /// Returns null on success, or a human-readable error string on failure.
  Future<String?> printBill(Map<String, dynamic> bill) async {
    // Ask for Bluetooth permission first (Android 12+). This path also runs
    // from the bill-success screen, so the guard must live here.
    final perm = await ensureBluetoothPermissions();
    if (!perm.granted) {
      return perm.permanentlyDenied
          ? 'Bluetooth permission is blocked. Allow it for BillEasy in Settings → Permissions.'
          : 'Allow Bluetooth permission to print the receipt.';
    }

    if (!await isBluetoothOn) {
      return 'Bluetooth is off. Turn it on and try again.';
    }
    final saved = await savedPrinter();
    if (saved == null) {
      return 'No printer selected. Choose a printer in Settings → Printer.';
    }
    final connected = await connect(saved.mac);
    if (!connected) {
      return 'Could not connect to ${saved.name}. Is the printer on and in range?';
    }

    final bytes = await _buildReceipt(bill);
    final ok = await PrintBluetoothThermal.writeBytes(bytes);
    return ok ? null : 'Printing failed. Try again.';
  }

  // ── Receipt layout (58mm / 48mm print area) ───────────────────────────────────

  Future<List<int>> _buildReceipt(Map<String, dynamic> bill) async {
    final profile = await CapabilityProfile.load();
    final g = Generator(PaperSize.mm58, profile);
    final prefs = await SharedPreferences.getInstance();

    final shopName = prefs.getString('shop_name') ?? 'My Shop';
    final shopAddress = prefs.getString('shop_address') ?? '';
    final shopMobile = prefs.getString('shop_mobile') ?? '';
    final shopGstin = prefs.getString('shop_gstin') ?? '';

    final billNumber = bill['bill_number']?.toString() ?? '';
    final customerName = bill['customer_name']?.toString() ?? 'Walk-in';
    final items = (bill['items'] as List?) ?? const [];
    final subtotal = _d(bill['subtotal']);
    final totalGst = _d(bill['total_gst']);
    final discount = _d(bill['discount']);
    final totalAmount = _d(bill['total_amount']);
    final amountPaid = _d(bill['amount_paid']);
    final amountDue = _d(bill['amount_due']);
    final paymentMode = (bill['payment_mode']?.toString() ?? 'cash').toUpperCase();

    final created = DateTime.tryParse(bill['created_at']?.toString() ?? '') ??
        DateTime.now();
    final dateStr = DateFormat('dd/MM/yyyy hh:mm a').format(created);

    final bytes = <int>[];

    // Header
    bytes.addAll(g.text(shopName,
        styles: const PosStyles(
            align: PosAlign.center,
            bold: true,
            height: PosTextSize.size2,
            width: PosTextSize.size2)));
    if (shopAddress.isNotEmpty) {
      bytes.addAll(
          g.text(shopAddress, styles: const PosStyles(align: PosAlign.center)));
    }
    if (shopMobile.isNotEmpty) {
      bytes.addAll(g.text('Ph: $shopMobile',
          styles: const PosStyles(align: PosAlign.center)));
    }
    if (shopGstin.isNotEmpty) {
      bytes.addAll(g.text('GSTIN: $shopGstin',
          styles: const PosStyles(align: PosAlign.center)));
    }
    bytes.addAll(g.hr());

    // Bill meta
    bytes.addAll(g.row([
      PosColumn(text: 'Bill: $billNumber', width: 7),
      PosColumn(
          text: dateStr, width: 5, styles: const PosStyles(align: PosAlign.right)),
    ]));
    bytes.addAll(g.text('Customer: $customerName'));
    bytes.addAll(g.hr());

    // Item header
    bytes.addAll(g.row([
      PosColumn(text: 'Item', width: 6, styles: const PosStyles(bold: true)),
      PosColumn(
          text: 'Qty',
          width: 2,
          styles: const PosStyles(bold: true, align: PosAlign.center)),
      PosColumn(
          text: 'Amt',
          width: 4,
          styles: const PosStyles(bold: true, align: PosAlign.right)),
    ]));

    // Items — long names print on their own line so they don't get clipped.
    for (final raw in items) {
      final it = Map<String, dynamic>.from(raw as Map);
      final name = it['name']?.toString() ?? '';
      final qty = _d(it['qty']);
      final lineTotal = _d(it['total']);

      if (name.length > 16) {
        // Full name on its own line, then qty/amount under it.
        bytes.addAll(g.text(name));
        bytes.addAll(g.row([
          PosColumn(text: '', width: 6),
          PosColumn(
              text: _qty(qty),
              width: 2,
              styles: const PosStyles(align: PosAlign.center)),
          PosColumn(
              text: lineTotal.toStringAsFixed(0),
              width: 4,
              styles: const PosStyles(align: PosAlign.right)),
        ]));
      } else {
        bytes.addAll(g.row([
          PosColumn(text: name, width: 6),
          PosColumn(
              text: _qty(qty),
              width: 2,
              styles: const PosStyles(align: PosAlign.center)),
          PosColumn(
              text: lineTotal.toStringAsFixed(0),
              width: 4,
              styles: const PosStyles(align: PosAlign.right)),
        ]));
      }
    }
    bytes.addAll(g.hr());

    // Totals
    bytes.addAll(_kv(g, 'Subtotal', subtotal));
    if (totalGst > 0) {
      bytes.addAll(_kv(g, 'CGST', totalGst / 2));
      bytes.addAll(_kv(g, 'SGST', totalGst / 2));
    }
    if (discount > 0) bytes.addAll(_kv(g, 'Discount', -discount));

    bytes.addAll(g.row([
      PosColumn(
          text: 'TOTAL',
          width: 6,
          styles: const PosStyles(bold: true, height: PosTextSize.size2)),
      PosColumn(
          text: 'Rs.${totalAmount.toStringAsFixed(2)}',
          width: 6,
          styles: const PosStyles(
              bold: true,
              align: PosAlign.right,
              height: PosTextSize.size2)),
    ]));
    bytes.addAll(g.hr());

    bytes.addAll(_kv(g, 'Paid ($paymentMode)', amountPaid));
    if (amountDue > 0) {
      bytes.addAll(g.row([
        PosColumn(text: 'DUE (Udhaar)', width: 7, styles: const PosStyles(bold: true)),
        PosColumn(
            text: 'Rs.${amountDue.toStringAsFixed(2)}',
            width: 5,
            styles: const PosStyles(bold: true, align: PosAlign.right)),
      ]));
    }

    bytes.addAll(g.feed(1));
    bytes.addAll(g.text('Thank you! Visit again.',
        styles: const PosStyles(align: PosAlign.center, bold: true)));
    bytes.addAll(g.feed(2));
    bytes.addAll(g.cut());

    return bytes;
  }

  // ── helpers ──────────────────────────────────────────────────────────────────

  List<int> _kv(Generator g, String label, double value) => g.row([
    PosColumn(text: label, width: 7),
    PosColumn(
        text: 'Rs.${value.toStringAsFixed(2)}',
        width: 5,
        styles: const PosStyles(align: PosAlign.right)),
  ]);

  double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;

  // Show "2" not "2.0" for whole units, but keep "1.5" for weighed goods.
  String _qty(double q) => q == q.roundToDouble()
      ? q.toInt().toString()
      : q.toStringAsFixed(2);
}