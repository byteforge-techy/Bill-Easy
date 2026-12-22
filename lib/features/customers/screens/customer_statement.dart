// ─────────────────────────────────────────────────────────────────────────────
// lib/features/customers/customer_statement.dart
//
// Generates and shares a customer's account statement (khata) as a PDF:
//   • Shop header + customer details
//   • Current outstanding (udhaar) highlighted at the top
//   • All-time ledger: every bill and payment, chronological, with a running
//     balance that reconciles to the outstanding
//   • A UPI QR for the outstanding amount, so they can pay straight from it
//
// Call: shareCustomerStatement(context, customerId);
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/upi/upi_qr.dart';

final _inr =
NumberFormat.currency(locale: 'en_IN', symbol: 'Rs.', decimalDigits: 0);
String _d(num? v) => _inr.format(v ?? 0);

Future<void> shareCustomerStatement(
    BuildContext context, int customerId) async {
  try {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Generating statement…')),
    );
    final file = await _buildStatementPdf(customerId);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/pdf')],
      subject: 'Account statement',
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
    );
  }
}

Future<File> _buildStatementPdf(int customerId) async {
  final db = await DbHelper.instance.db;
  final prefs = await SharedPreferences.getInstance();
  final shopName = prefs.getString('shop_name') ?? 'My Shop';
  final shopAddress = prefs.getString('shop_address') ?? '';
  final shopMobile = prefs.getString('shop_mobile') ?? '';
  final shopGstin = prefs.getString('shop_gstin') ?? '';
  final shopUpi = prefs.getString('shop_upi') ?? '';

  final cRes =
  await db.rawQuery("SELECT * FROM customers WHERE id = ?", [customerId]);
  final c = cRes.isNotEmpty ? cRes.first : <String, dynamic>{};
  final name = (c['name'] ?? 'Customer').toString();
  final mobile = (c['mobile'] ?? '').toString();
  final due = (c['total_due'] as num?)?.toDouble() ?? 0;

  // The payments ledger is the single source of truth for the khata:
  //   'credit'  = udhaar given (bill on credit, or an upward edit adjustment)
  //   'payment' = cash/UPI received (incl. downward edits)
  // Running balance = Σcredit − Σpayment, which reconciles EXACTLY to the
  // customer's stored total_due (both are derived from these same rows).
  // Reading bills.amount_due here used to double-count every payment.
  final entries = await db.rawQuery(
      "SELECT type, amount, notes, created_at "
          "FROM payments WHERE customer_id = ? "
          "ORDER BY created_at ASC, id ASC",
      [customerId]);

  double bal = 0;
  final rows = <List<String>>[];
  for (final e in entries) {
    final date = DateTime.tryParse(e['created_at']?.toString() ?? '');
    final dateStr = date != null ? DateFormat('dd/MM/yy').format(date) : '';
    final amt = (e['amount'] as num?)?.toDouble() ?? 0;
    final note = (e['notes'] ?? '').toString().trim();
    if (e['type'] == 'credit') {
      bal += amt;
      rows.add([
        dateStr,
        note.isEmpty ? 'Credit' : note,
        _d(amt),
        '-',
        _d(bal),
      ]);
    } else {
      bal -= amt;
      rows.add([
        dateStr,
        note.isEmpty ? 'Payment received' : note,
        '-',
        _d(amt),
        _d(bal),
      ]);
    }
  }

  final pdf = pw.Document();
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (ctx) => [
        // Shop header
        pw.Text(shopName,
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        if (shopAddress.isNotEmpty)
          pw.Text(shopAddress, style: const pw.TextStyle(fontSize: 9)),
        if (shopMobile.isNotEmpty)
          pw.Text('Mobile: $shopMobile',
              style: const pw.TextStyle(fontSize: 9)),
        if (shopGstin.isNotEmpty)
          pw.Text('GSTIN: $shopGstin', style: const pw.TextStyle(fontSize: 9)),
        pw.SizedBox(height: 14),

        pw.Text('STATEMENT OF ACCOUNT',
            style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex('185FA5'))),
        pw.Text('As on ${DateFormat('dd MMM yyyy').format(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 9)),
        pw.SizedBox(height: 8),

        pw.Text('Customer: $name',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        if (mobile.isNotEmpty)
          pw.Text('Mobile: $mobile', style: const pw.TextStyle(fontSize: 9)),
        pw.SizedBox(height: 10),

        // Outstanding box
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: due > 0
                ? PdfColor.fromHex('FAECE7')
                : PdfColor.fromHex('EAF3DE'),
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                  due > 0
                      ? 'Outstanding (Udhaar)'
                      : due < 0
                          ? 'Advance (in credit)'
                          : 'No dues',
                  style: pw.TextStyle(
                      fontSize: 12, fontWeight: pw.FontWeight.bold)),
              pw.Text(_d(due.abs()),
                  style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: due > 0
                          ? PdfColor.fromHex('712B13')
                          : PdfColor.fromHex('27500A'))),
            ],
          ),
        ),
        pw.SizedBox(height: 14),

        // Ledger table  (TableHelper is the modern API; if your pdf version is
        // older and this errors, change to pw.Table.fromTextArray)
        pw.TableHelper.fromTextArray(
          headers: const ['Date', 'Particulars', 'Debit', 'Credit', 'Balance'],
          data: rows,
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white),
          headerDecoration:
          pw.BoxDecoration(color: PdfColor.fromHex('185FA5')),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellAlignments: {
            0: pw.Alignment.centerLeft,
            1: pw.Alignment.centerLeft,
            2: pw.Alignment.centerRight,
            3: pw.Alignment.centerRight,
            4: pw.Alignment.centerRight,
          },
          columnWidths: {
            0: const pw.FlexColumnWidth(1.4),
            1: const pw.FlexColumnWidth(3.2),
            2: const pw.FlexColumnWidth(1.3),
            3: const pw.FlexColumnWidth(1.3),
            4: const pw.FlexColumnWidth(1.6),
          },
        ),
        pw.SizedBox(height: 18),

        // UPI QR to settle the outstanding
        if (due > 0 && shopUpi.isNotEmpty)
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: buildUpiUri(
                    upi: shopUpi,
                    name: shopName,
                    amount: due,
                    note: 'Statement - $name'),
                width: 72,
                height: 72,
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: pw.Text(
                    'Scan to pay ${_d(due)} via any UPI app (GPay / PhonePe / Paytm)',
                    style: const pw.TextStyle(fontSize: 10)),
              ),
            ],
          ),
      ],
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
      ),
    ),
  );

  final dir = await getTemporaryDirectory();
  final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_');
  final file = File('${dir.path}/Statement_$safe.pdf');
  await file.writeAsBytes(await pdf.save());
  return file;
}