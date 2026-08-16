import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/printing/thermal_printer_service.dart';

class BillListScreen extends StatefulWidget {
  const BillListScreen({super.key});

  @override
  State<BillListScreen> createState() => _BillListScreenState();
}

class _BillListScreenState extends State<BillListScreen> {
  List<Map<String, dynamic>> _bills = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _loading = true;
  String _statusFilter = 'all';
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final db = await DbHelper.instance.db;
    final result = await db.rawQuery(
      "SELECT * FROM bills ORDER BY created_at DESC",
    );
    if (mounted) {
      setState(() {
        _bills = result;
        _applyFilter();
        _loading = false;
      });
    }
  }

  void _applyFilter() {
    var list = _bills;
    if (_statusFilter != 'all') {
      list = list.where((b) => b['status'] == _statusFilter).toList();
    }
    final q = _searchCtrl.text.toLowerCase();
    if (q.isNotEmpty) {
      list = list
          .where((b) =>
      (b['bill_number'] ?? '').toString().toLowerCase().contains(q) ||
          (b['customer_name'] ?? '').toString().toLowerCase().contains(q))
          .toList();
    }
    setState(() => _filtered = list);
  }

  double get _totalAmount =>
      _filtered.fold(0, (s, b) => s + ((b['total_amount'] as num?)?.toDouble() ?? 0));
  int get _paidCount => _filtered.where((b) => b['status'] == 'paid').length;
  int get _unpaidCount => _filtered.where((b) => b['status'] != 'paid').length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(context.tr('nav_bills'),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Search
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => _applyFilter(),
              decoration: InputDecoration(
                hintText: context.tr('bills_search_hint'),
                prefixIcon: const Icon(Icons.search, size: 20),
                filled: true,
                fillColor: const Color(0xFFF5F5F5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),

          // Status filters
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: ['all', 'paid', 'partial', 'unpaid'].map((s) {
                final labels = {
                  'all': context.tr('bills_filter_all'),
                  'paid': context.tr('status_paid'),
                  'partial': context.tr('status_partial'),
                  'unpaid': context.tr('status_unpaid'),
                };
                final active = _statusFilter == s;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _statusFilter = s);
                      _applyFilter();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFF185FA5)
                            : const Color(0xFFF5F5F5),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(labels[s]!,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: active ? Colors.white : Colors.grey[600],
                          )),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          // Summary
          if (_filtered.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFE6F1FB),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${_filtered.length} ${context.tr('bills_count_word')}',
                      style: const TextStyle(
                          fontSize: 13, color: Color(0xFF0C447C))),
                  Text('₹${_fmtAmt(_totalAmount)}',
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0C447C))),
                  Text('✓ $_paidCount  ⏳ $_unpaidCount',
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF185FA5))),
                ],
              ),
            ),

          const SizedBox(height: 8),

          // Bill list
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _filtered.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.receipt_long_outlined,
                      size: 64, color: Colors.grey[300]),
                  const SizedBox(height: 12),
                  Text(context.tr('bills_none'),
                      style: const TextStyle(color: Colors.grey)),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () =>
                        context.push('/billing/new'),
                    icon: const Icon(Icons.add),
                    label: Text(context.tr('bills_create_first')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF185FA5),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            )
                : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _filtered.length,
                separatorBuilder: (_, __) =>
                const SizedBox(height: 8),
                itemBuilder: (_, i) => _BillCard(
                  bill: _filtered[i],
                  onTap: () => _showBillDetail(_filtered[i]),
                  onPrint: () => _printBill(_filtered[i]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showBillDetail(Map<String, dynamic> bill) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _BillDetailSheet(bill: bill),
    );

    // Refresh list if bill was deleted or updated
    if (result == 'deleted' || result == 'updated') {
      _load();
    }
  }

  Future<void> _printBill(Map<String, dynamic> bill) async {
    _snack('Printing…');
    final db = await DbHelper.instance.db;
    final items = await db.rawQuery(
        "SELECT * FROM bill_items WHERE bill_id = ?", [bill['id']]);
    final billForPrint = <String, dynamic>{
      ...bill,
      'items': items
          .map((it) => {
        'name': it['product_name'],
        'qty': it['quantity'],
        'total': it['total'],
      })
          .toList(),
    };
    final err = await ThermalPrinterService.instance.printBill(billForPrint);
    _snack(err ?? 'Receipt sent to printer ✓');
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  String _fmtAmt(double v) {
    if (v >= 100000) return '${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}K';
    return v.toStringAsFixed(0);
  }
}

// ─── Bill Card ────────────────────────────────────────────────────────────────
class _BillCard extends StatelessWidget {
  final Map<String, dynamic> bill;
  final VoidCallback onTap;
  final VoidCallback onPrint;
  const _BillCard({required this.bill, required this.onTap, required this.onPrint});

  @override
  Widget build(BuildContext context) {
    final status = bill['status'] as String? ?? 'paid';
    final amount = (bill['total_amount'] as num).toDouble();
    final due = (bill['amount_due'] as num?)?.toDouble() ?? 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(
                color: _statusColor(status).withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.receipt_long_outlined,
                  color: _statusColor(status), size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bill['bill_number'] ?? '',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text(
                    '${bill['customer_name'] ?? context.tr('dash_walkin')} • ${_formatDate(bill['created_at'] as String)}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                  if (due > 0)
                    Text('${context.tr('status_due')}: ₹${due.toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontSize: 11, color: Color(0xFFA32D2D))),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('₹${amount.toStringAsFixed(0)}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _statusBg(status),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(_statusLabel(context, status),
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: _statusColor(status))),
                ),
              ],
            ),
            const SizedBox(width: 4),
            IconButton(
              onPressed: onPrint,
              icon: const Icon(Icons.print_outlined, color: Color(0xFF185FA5)),
              tooltip: 'Print',
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'paid': return const Color(0xFF1D9E75);
      case 'partial': return const Color(0xFFBA7517);
      default: return const Color(0xFFA32D2D);
    }
  }

  Color _statusBg(String s) {
    switch (s) {
      case 'paid': return const Color(0xFFEAF3DE);
      case 'partial': return const Color(0xFFFAEEDA);
      default: return const Color(0xFFFAECE7);
    }
  }

  String _statusLabel(BuildContext context, String s) {
    switch (s) {
      case 'paid': return context.tr('status_paid').toUpperCase();
      case 'partial': return context.tr('status_partial').toUpperCase();
      default: return context.tr('status_unpaid').toUpperCase();
    }
  }

  String _formatDate(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    return '${d.day}/${d.month}/${d.year}';
  }
}

// ─── Bill Detail Sheet ────────────────────────────────────────────────────────
class _BillDetailSheet extends StatefulWidget {
  final Map<String, dynamic> bill;
  const _BillDetailSheet({required this.bill});

  @override
  State<_BillDetailSheet> createState() => _BillDetailSheetState();
}

class _BillDetailSheetState extends State<_BillDetailSheet> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  // Edit controllers
  String _paymentMode = '';
  double _amountPaid = 0;
  String _status = '';
  final _amountPaidCtrl = TextEditingController();
  bool _isEditing = false;
  bool _saving = false;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _paymentMode = widget.bill['payment_mode'] as String? ?? 'cash';
    _amountPaid = (widget.bill['amount_paid'] as num?)?.toDouble() ?? 0;
    _status = widget.bill['status'] as String? ?? 'paid';
    _amountPaidCtrl.text = _amountPaid.toStringAsFixed(0);
    _loadItems();
  }

  @override
  void dispose() {
    _amountPaidCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadItems() async {
    final db = await DbHelper.instance.db;
    final items = await db.rawQuery(
        "SELECT * FROM bill_items WHERE bill_id = ?",
        [widget.bill['id']]);
    if (mounted) setState(() { _items = items; _loading = false; });
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  // ── SHARE ──────────────────────────────────────────────────────────────────

  void _openShareMenu() {
    showModalBottomSheet(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.print_outlined, color: Color(0xFF185FA5)),
              title: const Text('Print receipt'),
              onTap: () { Navigator.pop(sheetCtx); _printReceipt(); },
            ),
            ListTile(
              leading: const Icon(Icons.chat, color: Color(0xFF25D366)),
              title: const Text('Send on WhatsApp'),
              onTap: () { Navigator.pop(sheetCtx); _shareWhatsApp(); },
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined, color: Color(0xFFA32D2D)),
              title: const Text('Share as PDF'),
              onTap: () { Navigator.pop(sheetCtx); _sharePdf(); },
            ),
          ],
        ),
      ),
    );
  }

  /// Reuse the thermal service. It builds its receipt from a bill map that needs
  /// an `items` list of {name, qty, total} — map our bill_items rows to that.
  Future<void> _printReceipt() async {
    setState(() => _sharing = true);
    final billForPrint = <String, dynamic>{
      ...widget.bill,
      'items': _items
          .map((it) => {
        'name': it['product_name'],
        'qty': it['quantity'],
        'total': it['total'],
      })
          .toList(),
    };
    final err = await ThermalPrinterService.instance.printBill(billForPrint);
    if (mounted) setState(() => _sharing = false);
    _snack(err ?? 'Receipt sent to printer ✓');
  }

  Future<void> _shareWhatsApp() async {
    final text = await _receiptText();
    final mobile = (widget.bill['customer_mobile'] ?? '')
        .toString()
        .replaceAll(RegExp(r'[^0-9]'), '');
    final phone = mobile.length == 10 ? '91$mobile' : mobile; // India default
    final uri = Uri.parse(
        'https://wa.me/$phone?text=${Uri.encodeComponent(text)}');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) _snack('Could not open WhatsApp');
  }

  Future<void> _sharePdf() async {
    setState(() => _sharing = true);
    try {
      final bytes = await _buildPdf();
      final num = (widget.bill['bill_number'] ?? 'bill').toString();
      await Printing.sharePdf(bytes: bytes, filename: '$num.pdf');
    } catch (e) {
      _snack('Could not create PDF');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  // Plain-text receipt for WhatsApp (₹ renders fine in chat).
  Future<String> _receiptText() async {
    final prefs = await SharedPreferences.getInstance();
    final shopName = prefs.getString('shop_name') ?? 'My Shop';
    final shopMobile = prefs.getString('shop_mobile') ?? '';
    final b = widget.bill;
    final sb = StringBuffer();
    sb.writeln('*$shopName*');
    if (shopMobile.isNotEmpty) sb.writeln('Ph: $shopMobile');
    sb.writeln('--------------------------------');
    sb.writeln('Bill: ${b['bill_number'] ?? ''}');
    sb.writeln('Customer: ${b['customer_name'] ?? 'Walk-in'}');
    sb.writeln('Date: ${_formatDate(b['created_at'] as String)}');
    sb.writeln('--------------------------------');
    for (final it in _items) {
      final name = it['product_name']?.toString() ?? '';
      final qty = (it['quantity'] as num?)?.toDouble() ?? 0;
      final qtyStr = qty == qty.roundToDouble()
          ? qty.toInt().toString()
          : qty.toStringAsFixed(2);
      final tot = (it['total'] as num?)?.toDouble() ?? 0;
      sb.writeln('$name x $qtyStr = ₹${tot.toStringAsFixed(0)}');
    }
    sb.writeln('--------------------------------');
    sb.writeln('Subtotal: ₹${_d(b['subtotal']).toStringAsFixed(2)}');
    if (_d(b['total_gst']) > 0) {
      sb.writeln('GST: ₹${_d(b['total_gst']).toStringAsFixed(2)}');
    }
    if (_d(b['discount']) > 0) {
      sb.writeln('Discount: -₹${_d(b['discount']).toStringAsFixed(2)}');
    }
    sb.writeln('*TOTAL: ₹${_d(b['total_amount']).toStringAsFixed(2)}*');
    sb.writeln('Paid: ₹${_d(b['amount_paid']).toStringAsFixed(2)}');
    if (_d(b['amount_due']) > 0) {
      sb.writeln('Due (Udhaar): ₹${_d(b['amount_due']).toStringAsFixed(2)}');
    }
    sb.writeln('--------------------------------');
    sb.writeln('Thank you! Visit again.');
    return sb.toString();
  }

  // A4 tax-invoice PDF. Uses "Rs." (built-in PDF fonts lack the ₹ glyph).
  Future<Uint8List> _buildPdf() async {
    final prefs = await SharedPreferences.getInstance();
    final shopName = prefs.getString('shop_name') ?? 'My Shop';
    final shopAddress = prefs.getString('shop_address') ?? '';
    final shopMobile = prefs.getString('shop_mobile') ?? '';
    final shopGstin = prefs.getString('shop_gstin') ?? '';
    final b = widget.bill;

    String rs(dynamic v) => 'Rs. ${_d(v).toStringAsFixed(2)}';

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Center(
              child: pw.Text(shopName,
                  style: pw.TextStyle(
                      fontSize: 20, fontWeight: pw.FontWeight.bold)),
            ),
            if (shopAddress.isNotEmpty)
              pw.Center(child: pw.Text(shopAddress)),
            if (shopMobile.isNotEmpty)
              pw.Center(child: pw.Text('Ph: $shopMobile')),
            if (shopGstin.isNotEmpty)
              pw.Center(child: pw.Text('GSTIN: $shopGstin')),
            pw.Divider(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Bill: ${b['bill_number'] ?? ''}'),
                pw.Text(_formatDate(b['created_at'] as String)),
              ],
            ),
            pw.Text('Customer: ${b['customer_name'] ?? 'Walk-in'}'),
            pw.SizedBox(height: 10),
            pw.Table.fromTextArray(
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              headerDecoration:
              const pw.BoxDecoration(color: PdfColors.grey300),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerRight,
                2: pw.Alignment.centerRight,
              },
              headers: ['Item', 'Qty', 'Amount'],
              data: _items.map((it) {
                final qty = (it['quantity'] as num?)?.toDouble() ?? 0;
                final qtyStr = qty == qty.roundToDouble()
                    ? qty.toInt().toString()
                    : qty.toStringAsFixed(2);
                return [
                  it['product_name']?.toString() ?? '',
                  qtyStr,
                  rs(it['total']),
                ];
              }).toList(),
            ),
            pw.SizedBox(height: 10),
            _pdfRow('Subtotal', rs(b['subtotal'])),
            if (_d(b['total_gst']) > 0) _pdfRow('GST', rs(b['total_gst'])),
            if (_d(b['discount']) > 0)
              _pdfRow('Discount', '- ${rs(b['discount'])}'),
            pw.Divider(),
            _pdfRow('TOTAL', rs(b['total_amount']), bold: true),
            _pdfRow('Paid', rs(b['amount_paid'])),
            if (_d(b['amount_due']) > 0)
              _pdfRow('Due (Udhaar)', rs(b['amount_due'])),
            pw.SizedBox(height: 20),
            pw.Center(child: pw.Text('Thank you! Visit again.')),
          ],
        ),
      ),
    );
    return doc.save();
  }

  pw.Widget _pdfRow(String k, String v, {bool bold = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(k,
            style: bold
                ? pw.TextStyle(fontWeight: pw.FontWeight.bold)
                : null),
        pw.Text(v,
            style: bold
                ? pw.TextStyle(fontWeight: pw.FontWeight.bold)
                : null),
      ],
    ),
  );

  double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;

  // ── EDIT / DELETE (unchanged) ───────────────────────────────────────────────

  Future<void> _saveEdit() async {
    setState(() => _saving = true);
    final db = await DbHelper.instance.db;
    final total = (widget.bill['total_amount'] as num).toDouble();
    final paid = double.tryParse(_amountPaidCtrl.text) ?? _amountPaid;
    final due = total - paid;

    final newStatus = paid >= total
        ? 'paid'
        : paid > 0
        ? 'partial'
        : 'unpaid';

    await db.update(
      'bills',
      {
        'payment_mode': _paymentMode,
        'amount_paid': paid,
        'amount_due': due < 0 ? 0 : due,
        'status': newStatus,
      },
      where: 'id = ?',
      whereArgs: [widget.bill['id']],
    );

    // Update customer udhaar if changed
    final customerId = widget.bill['customer_id'];
    if (customerId != null) {
      final oldDue = (widget.bill['amount_due'] as num?)?.toDouble() ?? 0;
      final newDue = due < 0 ? 0.0 : due;
      final diff = newDue - oldDue;
      if (diff != 0) {
        await db.rawUpdate(
          "UPDATE customers SET total_due = MAX(0, total_due + ?) WHERE id = ?",
          [diff, customerId],
        );
      }
    }

    if (!mounted) return;
    setState(() { _saving = false; _isEditing = false; });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.tr('bills_updated')),
        backgroundColor: const Color(0xFF1D9E75),
      ),
    );
    Navigator.pop(context, 'updated');
  }

  Future<void> _deleteBill() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(context.tr('bills_delete_title')),
        content: Text(
            '${context.tr('bills_delete_msg')}\n\n${widget.bill['bill_number']}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(context.tr('common_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(context.tr('common_delete'),
                style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final db = await DbHelper.instance.db;

    // Restore stock for each item
    for (final item in _items) {
      await db.rawUpdate(
        "UPDATE products SET stock = stock + ? WHERE id = ?",
        [item['quantity'], item['product_id']],
      );
    }

    // Restore udhaar if any
    final customerId = widget.bill['customer_id'];
    final amountDue = (widget.bill['amount_due'] as num?)?.toDouble() ?? 0;
    if (customerId != null && amountDue > 0) {
      await db.rawUpdate(
        "UPDATE customers SET total_due = MAX(0, total_due - ?) WHERE id = ?",
        [amountDue, customerId],
      );
    }

    // Delete bill items first (foreign key)
    await db.delete('bill_items',
        where: 'bill_id = ?', whereArgs: [widget.bill['id']]);

    // Delete bill
    await db.delete('bills',
        where: 'id = ?', whereArgs: [widget.bill['id']]);

    if (!mounted) return;
    // Capture messenger + text before pop so we don't use a stale context.
    final messenger = ScaffoldMessenger.of(context);
    final deletedMsg = context.tr('bills_deleted');
    Navigator.pop(context, 'deleted');
    messenger.showSnackBar(
      SnackBar(
        content: Text(deletedMsg),
        backgroundColor: const Color(0xFF1D9E75),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.bill;
    final status = _status;
    final total = (b['total_amount'] as num).toDouble();
    final due = (b['amount_due'] as num?)?.toDouble() ?? 0;

    // Localized payment-mode label for the "Paid (…)" row.
    final modeRaw = (b['payment_mode'] as String?) ?? '';
    final modeLabel = {
      'cash': context.tr('pay_cash'),
      'upi': context.tr('pay_upi'),
      'udhaar': context.tr('pay_udhaar'),
    }[modeRaw] ?? modeRaw;

    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      expand: false,
      builder: (_, ctrl) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),

            // Header row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b['bill_number'] ?? '',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w700)),
                        Text(b['customer_name'] ?? context.tr('dash_walkin'),
                            style: TextStyle(
                                color: Colors.grey[600], fontSize: 13)),
                      ]),
                ),

                // Share / Edit / Delete actions
                Row(children: [
                  IconButton(
                    onPressed: _sharing ? null : _openShareMenu,
                    icon: _sharing
                        ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.share_outlined,
                        color: Color(0xFF185FA5)),
                    tooltip: 'Share',
                  ),
                  if (!_isEditing)
                    IconButton(
                      onPressed: () =>
                          setState(() => _isEditing = true),
                      icon: const Icon(Icons.edit_outlined,
                          color: Color(0xFF185FA5)),
                      tooltip: context.tr('bills_edit_payment'),
                    ),
                  IconButton(
                    onPressed: _deleteBill,
                    icon: const Icon(Icons.delete_outline,
                        color: Colors.red),
                    tooltip: context.tr('bills_delete_tooltip'),
                  ),
                ]),
              ],
            ),

            // Status badge
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: status == 'paid'
                    ? const Color(0xFFEAF3DE)
                    : const Color(0xFFFAEEDA),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                context.tr('status_$status').toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: status == 'paid'
                      ? const Color(0xFF27500A)
                      : const Color(0xFF633806),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Divider(),

            // Edit payment mode
            if (_isEditing) ...[
              Text(context.tr('bills_edit_payment'),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Row(
                children: ['cash', 'upi', 'udhaar'].map((mode) {
                  final active = _paymentMode == mode;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _paymentMode = mode;
                        if (mode == 'udhaar') {
                          _amountPaidCtrl.text = '0';
                        } else {
                          _amountPaidCtrl.text =
                              total.toStringAsFixed(0);
                        }
                      }),
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding:
                        const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFFE6F1FB)
                              : const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: active
                                ? const Color(0xFF185FA5)
                                : Colors.transparent,
                          ),
                        ),
                        child: Text(context.tr('pay_$mode').toUpperCase(),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: active
                                  ? const Color(0xFF185FA5)
                                  : Colors.grey,
                            )),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _amountPaidCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: context.tr('bills_amount_paid'),
                  filled: true,
                  fillColor: const Color(0xFFF5F5F5),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        setState(() => _isEditing = false),
                    child: Text(context.tr('common_cancel')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _saving ? null : _saveEdit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF185FA5),
                      foregroundColor: Colors.white,
                    ),
                    child: _saving
                        ? const SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white))
                        : Text(context.tr('common_save')),
                  ),
                ),
              ]),
              const Divider(height: 20),
            ],

            // Items & totals
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                controller: ctrl,
                children: [
                  ..._items.map((item) => Padding(
                    padding:
                    const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${item['product_name']} × ${(item['quantity'] as num).toStringAsFixed(0)}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        Text(
                          '₹${(item['total'] as num).toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 13),
                        ),
                      ],
                    ),
                  )),
                  const Divider(),
                  _row(context.tr('bill_subtotal'),
                      '₹${(b['subtotal'] as num).toStringAsFixed(2)}'),
                  if ((b['total_gst'] as num) > 0)
                    _row('GST',
                        '₹${(b['total_gst'] as num).toStringAsFixed(2)}'),
                  if ((b['discount'] as num?) != null &&
                      (b['discount'] as num) > 0)
                    _row(context.tr('bill_discount_label'),
                        '-₹${(b['discount'] as num).toStringAsFixed(2)}'),
                  const Divider(),
                  _row(context.tr('bill_total'),
                      '₹${total.toStringAsFixed(2)}',
                      bold: true),
                  _row('${context.tr('success_paid')} ($modeLabel)',
                      '₹${(b['amount_paid'] as num).toStringAsFixed(2)}'),
                  if (due > 0)
                    _row(context.tr('status_due'),
                        '₹${due.toStringAsFixed(2)}',
                        color: const Color(0xFFA32D2D)),
                  const SizedBox(height: 8),
                  Text(
                    '${context.tr('bills_date')}: ${_formatDate(b['created_at'] as String)}',
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey[500]),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value,
      {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight:
                  bold ? FontWeight.w600 : FontWeight.normal)),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight:
                  bold ? FontWeight.w600 : FontWeight.normal,
                  color: color)),

        ],
      ),
    );
  }

  String _formatDate(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    return '${d.day}/${d.month}/${d.year}';
  }
}