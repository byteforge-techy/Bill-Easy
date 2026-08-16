// ─────────────────────────────────────────────────────────────────────────────
// lib/features/reports/screens/gst_report_screen.dart
//
// Filing-ready GST summary for a chosen month:
//   • Rate-wise: taxable value + CGST/SGST per GST slab  (for GSTR-3B / GSTR-1)
//   • HSN-wise:  qty, taxable value, tax per HSN code      (HSN summary in GSTR-1)
//   • PDF export to share with the shopkeeper's CA on WhatsApp
//
// Respects the shop's registration type:
//   • Regular      → full rate/HSN report
//   • Composition  → no GST collected; shows turnover for CMP-08
//   • Unregistered → no return to file
//
// Rates are grouped from the data, not hardcoded, so it stays correct as slabs
// change. Tax split shown as CGST/SGST (intra-state); IGST is not tracked.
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
import '../../../core/gst/gst_settings.dart';

const _brand = Color(0xFF185FA5);
const _ink = Color(0xFF14223A);
const _muted = Color(0xFF6B7280);

String _money(num? v) => '₹${((v ?? 0).toDouble()).toStringAsFixed(2)}';
String _rate(num? v) => '${(v ?? 0).toStringAsFixed(v != null && v % 1 == 0 ? 0 : 1)}%';

class GstReportScreen extends StatefulWidget {
  const GstReportScreen({super.key});

  @override
  State<GstReportScreen> createState() => _GstReportScreenState();
}

class _GstReportScreenState extends State<GstReportScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  GstProfile? _profile;
  bool _loading = true;

  List<Map<String, dynamic>> _rateRows = [];
  List<Map<String, dynamic>> _hsnRows = [];
  double _totalTaxable = 0;
  double _totalTax = 0;
  double _turnover = 0;

  String get _ym => DateFormat('yyyy-MM').format(_month);
  String get _monthLabel => DateFormat('MMMM yyyy').format(_month);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final db = await DbHelper.instance.db;
    final profile = await GstSettings.profile();

    final turnoverQ = await db.rawQuery(
        "SELECT COALESCE(SUM(total_amount),0) as t FROM bills WHERE strftime('%Y-%m', created_at) = ?",
        [_ym]);
    final turnover = (turnoverQ.first['t'] as num?)?.toDouble() ?? 0;

    List<Map<String, dynamic>> rateRows = [];
    List<Map<String, dynamic>> hsnRows = [];
    double totalTaxable = 0, totalTax = 0;

    if (profile.chargesGst) {
      rateRows = await db.rawQuery('''
        SELECT bi.gst_rate as rate,
               SUM(bi.total - bi.gst_amount) as taxable,
               SUM(bi.gst_amount) as tax
        FROM bill_items bi
        JOIN bills b ON bi.bill_id = b.id
        WHERE strftime('%Y-%m', b.created_at) = ?
        GROUP BY bi.gst_rate
        ORDER BY bi.gst_rate
      ''', [_ym]);

      hsnRows = await db.rawQuery('''
        SELECT COALESCE(NULLIF(bi.hsn_code,''), '—') as hsn,
               bi.gst_rate as rate,
               SUM(bi.quantity) as qty,
               SUM(bi.total - bi.gst_amount) as taxable,
               SUM(bi.gst_amount) as tax
        FROM bill_items bi
        JOIN bills b ON bi.bill_id = b.id
        WHERE strftime('%Y-%m', b.created_at) = ?
        GROUP BY bi.hsn_code, bi.gst_rate
        ORDER BY bi.hsn_code
      ''', [_ym]);

      for (final r in rateRows) {
        totalTaxable += (r['taxable'] as num?)?.toDouble() ?? 0;
        totalTax += (r['tax'] as num?)?.toDouble() ?? 0;
      }
    }

    if (mounted) {
      setState(() {
        _profile = profile;
        _turnover = turnover;
        _rateRows = rateRows;
        _hsnRows = hsnRows;
        _totalTaxable = totalTaxable;
        _totalTax = totalTax;
        _loading = false;
      });
    }
  }

  void _shiftMonth(int by) {
    setState(() => _month = DateTime(_month.year, _month.month + by, 1));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: const Text('GST report'),
        backgroundColor: const Color(0xFFF4F6F8),
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          if (!_loading && (_profile?.chargesGst ?? false))
            IconButton(
              icon: const Icon(Icons.ios_share, color: _brand),
              tooltip: 'Share for CA',
              onPressed: _export,
            ),
        ],
      ),
      body: Column(
        children: [
          // Month selector
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                    onPressed: () => _shiftMonth(-1),
                    icon: const Icon(Icons.chevron_left)),
                Text(_monthLabel,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16, color: _ink)),
                IconButton(
                  onPressed: _month.isBefore(
                      DateTime(DateTime.now().year, DateTime.now().month, 1))
                      ? () => _shiftMonth(1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _body(),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    final p = _profile!;
    if (!p.chargesGst) {
      // Composition / Unregistered
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.type == GstType.composition
                    ? 'Composition scheme'
                    : 'Not registered for GST',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
                const SizedBox(height: 8),
                Text(
                  p.type == GstType.composition
                      ? 'You do not collect GST, so there is no GSTR-1/3B to file. '
                      'Composition dealers file CMP-08 (quarterly) based on turnover.'
                      : 'No GST registration, so no GST return is required.',
                  style: const TextStyle(fontSize: 13, color: _muted, height: 1.4),
                ),
                const Divider(height: 26),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Turnover ($_monthLabel)',
                        style: const TextStyle(color: _muted)),
                    Text(_money(_turnover),
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: _ink)),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }

    // Regular dealer — full report
    if (_rateRows.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text('No sales in this month.',
              style: TextStyle(color: _muted)),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Summary
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Column(
            children: [
              _kv('Taxable value', _money(_totalTaxable)),
              _kv('CGST', _money(_totalTax / 2)),
              _kv('SGST', _money(_totalTax / 2)),
              const Divider(height: 18),
              _kv('Total GST', _money(_totalTax), bold: true),
              _kv('Total invoice value', _money(_totalTaxable + _totalTax),
                  bold: true),
            ],
          ),
        ),
        const SizedBox(height: 18),

        _sectionTitle('Rate-wise summary'),
        const SizedBox(height: 8),
        _table(
          header: const ['Rate', 'Taxable', 'CGST', 'SGST'],
          flex: const [2, 3, 3, 3],
          rows: _rateRows.map((r) {
            final tax = (r['tax'] as num?)?.toDouble() ?? 0;
            return [
              _rate(r['rate'] as num?),
              _money(r['taxable'] as num?),
              _money(tax / 2),
              _money(tax / 2),
            ];
          }).toList(),
        ),
        const SizedBox(height: 18),

        _sectionTitle('HSN-wise summary'),
        const SizedBox(height: 8),
        _table(
          header: const ['HSN', 'Rate', 'Qty', 'Taxable', 'Tax'],
          flex: const [3, 2, 2, 3, 3],
          rows: _hsnRows.map((r) {
            return [
              (r['hsn'] ?? '—').toString(),
              _rate(r['rate'] as num?),
              ((r['qty'] as num?) ?? 0).toStringAsFixed(0),
              _money(r['taxable'] as num?),
              _money(r['tax'] as num?),
            ];
          }).toList(),
        ),
        if (_hsnRows.any((r) => (r['hsn'] ?? '—') == '—'))
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Tip: items showing "—" have no HSN code. Add HSN codes to those '
                  'products for a complete GSTR-1.',
              style: TextStyle(fontSize: 11, color: _muted),
            ),
          ),
        const SizedBox(height: 16),
        const Text(
          'CGST/SGST split assumes local (intra-state) sales. Share this with '
              'your CA for GSTR-1 / GSTR-3B.',
          style: TextStyle(fontSize: 11, color: _muted),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _sectionTitle(String t) => Text(t,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink));

  Widget _kv(String k, String v, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(k,
            style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
                color: bold ? _ink : _muted)),
        Text(v,
            style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: _ink)),
      ],
    ),
  );

  Widget _table({
    required List<String> header,
    required List<int> flex,
    required List<List<String>> rows,
  }) {
    Widget cell(String t, int f, {bool head = false, bool first = false}) =>
        Expanded(
          flex: f,
          child: Text(t,
              textAlign: first ? TextAlign.left : TextAlign.right,
              style: TextStyle(
                  fontSize: 11.5,
                  color: head ? Colors.white : _ink,
                  fontWeight: head ? FontWeight.w700 : FontWeight.normal)),
        );

    return Container(
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: _brand,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                for (var i = 0; i < header.length; i++)
                  cell(header[i], flex[i], head: true, first: i == 0),
              ],
            ),
          ),
          for (final row in rows)
            Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  for (var i = 0; i < row.length; i++)
                    cell(row[i], flex[i], first: i == 0),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ── PDF export ────────────────────────────────────────────────────────────
  Future<void> _export() async {
    try {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Generating…')));
      final prefs = await SharedPreferences.getInstance();
      final shopName = prefs.getString('shop_name') ?? 'My Shop';
      final gstin = prefs.getString('shop_gstin') ?? '';

      final pdf = pw.Document();
      pdf.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          pw.Text(shopName,
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          if (gstin.isNotEmpty)
            pw.Text('GSTIN: $gstin', style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 10),
          pw.Text('GST SUMMARY — $_monthLabel',
              style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('185FA5'))),
          pw.SizedBox(height: 12),
          pw.Text('Rate-wise', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headers: const ['Rate', 'Taxable', 'CGST', 'SGST'],
            data: _rateRows.map((r) {
              final tax = (r['tax'] as num?)?.toDouble() ?? 0;
              return [
                _rate(r['rate'] as num?),
                _money(r['taxable'] as num?),
                _money(tax / 2),
                _money(tax / 2),
              ];
            }).toList(),
            headerStyle: pw.TextStyle(
                fontSize: 9, color: PdfColors.white, fontWeight: pw.FontWeight.bold),
            headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('185FA5')),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 14),
          pw.Text('HSN-wise', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headers: const ['HSN', 'Rate', 'Qty', 'Taxable', 'Tax'],
            data: _hsnRows.map((r) {
              return [
                (r['hsn'] ?? '—').toString(),
                _rate(r['rate'] as num?),
                ((r['qty'] as num?) ?? 0).toStringAsFixed(0),
                _money(r['taxable'] as num?),
                _money(r['tax'] as num?),
              ];
            }).toList(),
            headerStyle: pw.TextStyle(
                fontSize: 9, color: PdfColors.white, fontWeight: pw.FontWeight.bold),
            headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('185FA5')),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(color: PdfColor.fromHex('F0F4F8')),
            child: pw.Column(children: [
              _pdfTotal('Taxable value', _totalTaxable),
              _pdfTotal('Total GST (CGST+SGST)', _totalTax),
              _pdfTotal('Total invoice value', _totalTaxable + _totalTax),
            ]),
          ),
          pw.SizedBox(height: 8),
          pw.Text('Intra-state (CGST/SGST) basis. For GSTR-1 / GSTR-3B filing.',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
        ],
      ));

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/GST_${_ym}.pdf');
      await file.writeAsBytes(await pdf.save());
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      await Share.shareXFiles([XFile(file.path, mimeType: 'application/pdf')],
          subject: 'GST summary $_monthLabel');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  pw.Widget _pdfTotal(String k, double v) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text(k, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
      pw.Text(_money(v),
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
    ]),
  );
}