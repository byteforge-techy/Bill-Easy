import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/printing/thermal_printer_service.dart';
import '../../../core/gst/gst_settings.dart';
import '../../../core/upi/upi_qr.dart';
import '../../../core/l10n/app_localizations.dart';

class BillSuccessScreen extends StatelessWidget {
  final dynamic bill;
  const BillSuccessScreen({super.key, required this.bill});

  @override
  Widget build(BuildContext context) {
    final b = Map<String, dynamic>.from(bill as Map);
    final billNumber = b['bill_number'] as String;
    final customerName = b['customer_name'] as String;
    final totalAmount = (b['total_amount'] as num).toDouble();
    final amountPaid = (b['amount_paid'] as num).toDouble();
    final amountDue = (b['amount_due'] as num).toDouble();
    final paymentMode = b['payment_mode'] as String;
    final status = b['status'] as String;
    final items = b['items'] as List;

    Future<void> _printReceipt(BuildContext context, Map<String, dynamic> b) async {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('success_printing'))),
      );
      final err = await ThermalPrinterService.instance.printBill(b);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
        // No printer chosen yet → send them to pick one.
        if (err.contains('No printer')) context.push('/printer');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('success_printed'))),
        );
      }
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 20),
              Container(
                width: 80, height: 80,
                decoration: const BoxDecoration(
                    color: Color(0xFFEAF3DE), shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded,
                    color: Color(0xFF1D9E75), size: 44),
              ),
              const SizedBox(height: 16),
              Text(context.tr('success_title'),
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(billNumber,
                  style: TextStyle(fontSize: 14, color: Colors.grey[600])),
              const SizedBox(height: 4),
              Text(customerName,
                  style: const TextStyle(fontSize: 14, color: Colors.grey)),
              const SizedBox(height: 20),

              // Amount card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16)),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(context.tr('success_total_amount'),
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 13)),
                        Text('₹${totalAmount.toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(context.tr('success_paid'),
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 13)),
                        Text('₹${amountPaid.toStringAsFixed(2)} (${paymentMode.toUpperCase()})',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w500)),
                      ],
                    ),
                    if (amountDue > 0) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                            color: const Color(0xFFFAECE7),
                            borderRadius: BorderRadius.circular(8)),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(context.tr('success_due'),
                                style: const TextStyle(
                                    color: Color(0xFF712B13), fontSize: 13)),
                            Text('₹${amountDue.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    color: Color(0xFF712B13),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 20),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(
                        color: status == 'paid'
                            ? const Color(0xFFEAF3DE)
                            : const Color(0xFFFAEEDA),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status == 'paid'
                            ? context.tr('success_fully_paid')
                            : status == 'partial'
                            ? context.tr('success_partially_paid')
                            : context.tr('success_unpaid'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: status == 'paid'
                              ? const Color(0xFF27500A)
                              : const Color(0xFF633806),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Items
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('pay_items'),
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    ...items.map((item) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${item['name']} × ${(item['qty'] as num) % 1 == 0 ? (item['qty'] as num).toInt() : item['qty']} ${item['unit'] ?? ''}',
                              style: const TextStyle(fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '₹${(item['total'] as num).toStringAsFixed(0)}',
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    )),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Share PDF button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 20),
                  label: Text(context.tr('success_share_pdf'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  onPressed: () => _sharePdf(context, b),
                ),
              ),

              FilledButton.icon(
                icon: const Icon(Icons.print, size: 20),
                label: Text(context.tr('success_print_receipt')),
                onPressed: () => _printReceipt(context, b),
              ),

              const SizedBox(height: 10),

              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      side: const BorderSide(color: Color(0xFF185FA5)),
                    ),
                    icon: const Icon(Icons.add, size: 18,
                        color: Color(0xFF185FA5)),
                    label: Text(context.tr('dash_new_bill'),
                        style: const TextStyle(color: Color(0xFF185FA5))),
                    onPressed: () => context.go('/billing/new'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.home_outlined, size: 18),
                    label: Text(context.tr('success_dashboard')),
                    onPressed: () => context.go('/'),
                  ),
                ),
              ]),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _sharePdf(BuildContext context, Map<String, dynamic> b) async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(children: [
            const SizedBox(
                width: 18, height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white)),
            const SizedBox(width: 12),
            Text(context.tr('success_generating_pdf')),
          ]),
          duration: const Duration(seconds: 10),
          backgroundColor: const Color(0xFF185FA5),
        ),
      );

      final file = await _generatePdf(b);

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();

      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/pdf')],
        subject: 'Bill ${b['bill_number']} - ${b['customer_name']}',
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('${context.tr('common_error')}: $e'),
            backgroundColor: Colors.red),
      );
    }
  }

  // ── PDF stays in English (tax document, CA-friendly) ───────────────────────
  Future<File> _generatePdf(Map<String, dynamic> b) async {
    final prefs = await SharedPreferences.getInstance();
    final shopName = prefs.getString('shop_name') ?? 'My Shop';
    final shopAddress = prefs.getString('shop_address') ?? '';
    final shopMobile = prefs.getString('shop_mobile') ?? '';
    final shopGstin = prefs.getString('shop_gstin') ?? '';
    final shopLogoPath = prefs.getString('shop_logo');
    final gst = await GstSettings.profile();
    final shopUpi = prefs.getString('shop_upi') ?? '';
    // Load logo image if exists
    pw.MemoryImage? logoImage;
    if (shopLogoPath != null) {
      final logoFile = File(shopLogoPath);
      if (await logoFile.exists()) {
        logoImage = pw.MemoryImage(await logoFile.readAsBytes());
      }
    }

    final items = b['items'] as List;
    final totalAmount = (b['total_amount'] as num).toDouble();
    final amountPaid = (b['amount_paid'] as num).toDouble();
    final amountDue = (b['amount_due'] as num).toDouble();
    final subtotal = (b['subtotal'] as num).toDouble();
    final totalGst = (b['total_gst'] as num).toDouble();
    final discount = (b['discount'] as num).toDouble();
    final status = b['status'] as String;
    final paymentMode = b['payment_mode'] as String;

    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(24),
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [

            // ── Header with logo ──────────────────────────────────────
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('185FA5'),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  if (logoImage != null) ...[
                    pw.Container(
                      width: 52, height: 52,
                      decoration: pw.BoxDecoration(
                        color: PdfColors.white,
                        borderRadius: pw.BorderRadius.circular(8),
                      ),
                      child: pw.ClipRRect(
                        horizontalRadius: 8,
                        verticalRadius: 8,
                        child: pw.Image(logoImage, fit: pw.BoxFit.cover),
                      ),
                    ),
                    pw.SizedBox(width: 12),
                  ],
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(shopName,
                            style: pw.TextStyle(
                                color: PdfColors.white,
                                fontSize: 16,
                                fontWeight: pw.FontWeight.bold)),
                        if (shopAddress.isNotEmpty)
                          pw.Text(shopAddress,
                              style: const pw.TextStyle(
                                  color: PdfColors.white, fontSize: 9)),
                        if (shopMobile.isNotEmpty)
                          pw.Text('Mobile: $shopMobile',
                              style: const pw.TextStyle(
                                  color: PdfColors.white, fontSize: 9)),
                        if (shopGstin.isNotEmpty)
                          pw.Text('GSTIN: $shopGstin',
                              style: const pw.TextStyle(
                                  color: PdfColors.white, fontSize: 9)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 12),

            // ── Bill info ─────────────────────────────────────────────
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(gst.invoiceTitle.toUpperCase(),
                          style: pw.TextStyle(
                              fontSize: 13,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColor.fromHex('185FA5'))),
                      pw.Text('Bill No: ${b['bill_number']}',
                          style: const pw.TextStyle(fontSize: 10)),
                      pw.Text('Date: ${_formatDate(DateTime.now())}',
                          style: const pw.TextStyle(fontSize: 10)),
                    ]),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 10, vertical: 6),
                  decoration: pw.BoxDecoration(
                    color: status == 'paid'
                        ? PdfColor.fromHex('EAF3DE')
                        : PdfColor.fromHex('FAEEDA'),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Text(
                    status.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: status == 'paid'
                          ? PdfColor.fromHex('27500A')
                          : PdfColor.fromHex('633806'),
                    ),
                  ),
                ),
              ],
            ),

            // ── Customer ──────────────────────────────────────────────
            if (b['customer_name'] != 'Walk-in') ...[
              pw.SizedBox(height: 8),
              pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('F5F5F5'),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Text('Bill to: ${b['customer_name']}',
                    style: pw.TextStyle(
                        fontSize: 11, fontWeight: pw.FontWeight.bold)),
              ),
            ],

            pw.SizedBox(height: 12),
            pw.Divider(thickness: 0.5),

            // ── Items table header ────────────────────────────────────
            pw.Row(children: [
              pw.Expanded(flex: 4,
                  child: pw.Text('Item',
                      style: pw.TextStyle(
                          fontSize: 10, fontWeight: pw.FontWeight.bold))),
              pw.Expanded(flex: 1,
                  child: pw.Text('Qty',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                          fontSize: 10, fontWeight: pw.FontWeight.bold))),
              pw.Expanded(flex: 2,
                  child: pw.Text('Rate',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                          fontSize: 10, fontWeight: pw.FontWeight.bold))),
              pw.Expanded(flex: 2,
                  child: pw.Text('Amount',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                          fontSize: 10, fontWeight: pw.FontWeight.bold))),
            ]),
            pw.Divider(thickness: 0.5),

            // ── Items ─────────────────────────────────────────────────
            ...items.map((item) => pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Row(children: [
                pw.Expanded(flex: 4,
                    child: pw.Text(item['name'],
                        style: const pw.TextStyle(fontSize: 10))),
                pw.Expanded(flex: 1,
                    child: pw.Text(
                        '${(item['qty'] as num) % 1 == 0 ? (item['qty'] as num).toInt() : item['qty']}',
                        textAlign: pw.TextAlign.center,
                        style: const pw.TextStyle(fontSize: 10))),
                pw.Expanded(flex: 2,
                    child: pw.Text(
                        'Rs.${(item['selling_price'] as num).toStringAsFixed(0)}',
                        textAlign: pw.TextAlign.center,
                        style: const pw.TextStyle(fontSize: 10))),
                pw.Expanded(flex: 2,
                    child: pw.Text(
                        'Rs.${(item['total'] as num).toStringAsFixed(0)}',
                        textAlign: pw.TextAlign.right,
                        style: const pw.TextStyle(fontSize: 10))),
              ]),
            )),

            pw.Divider(thickness: 0.5),
            pw.SizedBox(height: 4),

            // ── Totals ────────────────────────────────────────────────
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.SizedBox(
                width: 180,
                child: pw.Column(children: [
                  if (totalGst > 0) ...[
                    _pdfRow('Subtotal', 'Rs.${subtotal.toStringAsFixed(2)}'),
                    _pdfRow('CGST', 'Rs.${(totalGst / 2).toStringAsFixed(2)}'),
                    _pdfRow('SGST', 'Rs.${(totalGst / 2).toStringAsFixed(2)}'),
                  ],
                  if (discount > 0)
                    _pdfRow('Discount', '-Rs.${discount.toStringAsFixed(2)}'),
                  pw.Divider(thickness: 0.5),
                  _pdfRow('Total', 'Rs.${totalAmount.toStringAsFixed(2)}',
                      bold: true),
                  _pdfRow('Paid (${paymentMode.toUpperCase()})',
                      'Rs.${amountPaid.toStringAsFixed(2)}'),
                  if (amountDue > 0)
                    _pdfRow('Due', 'Rs.${amountDue.toStringAsFixed(2)}',
                        color: PdfColors.red),
                ]),
              ),
            ),

            pw.Spacer(),
            if (shopUpi.isNotEmpty) ...[
              pw.Divider(thickness: 0.5),
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: buildUpiUri(
                        upi: shopUpi,
                        name: shopName,
                        amount: totalAmount,
                        note: b['bill_number']?.toString()),
                    width: 64,
                    height: 64,
                  ),
                  pw.SizedBox(width: 10),
                  pw.Expanded(
                    child: pw.Text(
                        'Scan to pay Rs.${totalAmount.toStringAsFixed(2)} via any UPI app',
                        style: const pw.TextStyle(fontSize: 9)),
                  ),
                ],
              ),
            ],
            pw.Divider(thickness: 0.5),
            if (gst.declaration != null)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 6),
                child: pw.Text(gst.declaration!,
                    style: pw.TextStyle(
                        fontSize: 9,
                        fontStyle: pw.FontStyle.italic,
                        color: PdfColors.grey700)),
              ),
            pw.Center(
              child: pw.Text('Thank you for your business!',
                  style: const pw.TextStyle(
                      fontSize: 10, color: PdfColors.grey)),
            ),
          ],
        ),
      ),
    );

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${b['bill_number']}.pdf');
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  pw.Widget _pdfRow(String label, String value,
      {bool bold = false, PdfColor? color}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label,
              style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight:
                  bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          pw.Text(value,
              style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight:
                  bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                  color: color)),
        ],
      ),
    );
  }

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}