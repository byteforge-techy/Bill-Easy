import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/upi/upi_qr.dart';
import '../../../core/l10n/app_localizations.dart';

class PaymentScreen extends StatefulWidget {
  final dynamic bill;
  const PaymentScreen({super.key, required this.bill});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  String _paymentMode = 'cash';
  final _paidCtrl = TextEditingController();
  bool _saving = false;

  late Map<String, dynamic> _bill;
  late double _totalAmount;

  @override
  void initState() {
    super.initState();
    _bill = Map<String, dynamic>.from(widget.bill as Map);
    _totalAmount = (_bill['total_amount'] as num).toDouble();
    _paidCtrl.text = _totalAmount.toStringAsFixed(0);
  }

  @override
  void dispose() {
    _paidCtrl.dispose();
    super.dispose();
  }

  double get _amountPaid => double.tryParse(_paidCtrl.text) ?? 0;
  double get _change => _amountPaid - _totalAmount;
  double get _due => _totalAmount - _amountPaid;

  Future<String> _nextBillNumber(db) async {
    final result = await db.rawQuery(
        "SELECT COUNT(*) as count FROM bills");
    final count = (result.first['count'] as int) + 1;
    return 'INV-${count.toString().padLeft(4, '0')}';
  }

  Future<void> _confirmPayment() async {
    setState(() => _saving = true);

    try {
      final db = await DbHelper.instance.db;
      final billNumber = await _nextBillNumber(db);
      final items = _bill['items'] as List;
      final customer = _bill['customer'] as Map<String, dynamic>?;

      final status = _amountPaid >= _totalAmount
          ? 'paid'
          : _amountPaid > 0
          ? 'partial'
          : 'unpaid';

      // Save bill
      final billId = await db.insert('bills', {
        'bill_number': billNumber,
        'customer_id': customer?['id'],
        'customer_name': customer?['name'] ?? 'Walk-in',
        'subtotal': _bill['subtotal'],
        'total_gst': _bill['total_gst'],
        'discount': _bill['discount'],
        'total_amount': _totalAmount,
        'payment_mode': _paymentMode,
        'amount_paid': _amountPaid,
        'amount_due': _due > 0 ? _due : 0,
        'status': status,
        'created_at': DateTime.now().toIso8601String(),
      });

      // Save bill items + deduct stock
      for (final item in items) {
        await db.insert('bill_items', {
          'bill_id': billId,
          'product_id': item['product_id'],
          'product_name': item['name'],
          'quantity': item['qty'],
          'unit': item['unit'],
          'selling_price': item['selling_price'],
          'gst_rate': item['gst_rate'],
          'gst_amount': item['gst_amount'],
          'total': item['total'],
        });

        // Deduct stock
        await db.rawUpdate(
          "UPDATE products SET stock = stock - ? WHERE id = ?",
          [item['qty'], item['product_id']],
        );
      }

      // Update udhaar if partial/unpaid
      if (customer != null && _due > 0) {
        await db.rawUpdate(
          "UPDATE customers SET total_due = total_due + ? WHERE id = ?",
          [_due, customer['id']],
        );

        // Record in payments table
        await db.insert('payments', {
          'customer_id': customer['id'],
          'bill_id': billId,
          'amount': _due,
          'type': 'credit',
          'notes': 'Bill $billNumber',
          'created_at': DateTime.now().toIso8601String(),
        });
      }

      if (!mounted) return;

      // Go to success screen
      context.go('/billing/success', extra: {
        'bill_number': billNumber,
        'customer_name': customer?['name'] ?? 'Walk-in',
        'total_amount': _totalAmount,
        'amount_paid': _amountPaid,
        'amount_due': _due > 0 ? _due : 0,
        'payment_mode': _paymentMode,
        'status': status,
        'customer_mobile': customer?['mobile'],
        'items': items,
        'subtotal': _bill['subtotal'],
        'total_gst': _bill['total_gst'],
        'discount': _bill['discount'],
      });

    } catch (e) {
      setState(() => _saving = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('${context.tr('common_error')}: $e'),
            backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(context.tr('pay_title'),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [

                  // Bill amount card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF185FA5),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Text(context.tr('pay_bill_amount'),
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 13)),
                        const SizedBox(height: 6),
                        Text('₹${_totalAmount.toStringAsFixed(2)}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 36,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(
                          (_bill['customer'] as Map?)?['name'] ??
                              context.tr('cust_walkin'),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Payment mode
                  Text(context.tr('pay_mode'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _modeBtn('cash', Icons.money_rounded,
                          context.tr('pay_cash')),
                      const SizedBox(width: 10),
                      _modeBtn('upi', Icons.qr_code_rounded,
                          context.tr('pay_upi')),
                      const SizedBox(width: 10),
                      _modeBtn('udhaar', Icons.book_outlined,
                          context.tr('pay_udhaar')),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Amount received
                  if (_paymentMode != 'udhaar') ...[
                    Text(context.tr('pay_amount_received'),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _paidCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w600),
                      decoration: InputDecoration(
                        prefixText: '₹ ',
                        prefixStyle: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                            color: Colors.black54),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade200),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade200),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Quick amounts
                    Wrap(
                      spacing: 8,
                      children: _quickAmounts().map((amt) => GestureDetector(
                        onTap: () => setState(() =>
                        _paidCtrl.text = amt.toStringAsFixed(0)),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: _amountPaid == amt
                                ? const Color(0xFFE6F1FB)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _amountPaid == amt
                                  ? const Color(0xFF185FA5)
                                  : Colors.grey.shade200,
                            ),
                          ),
                          child: Text('₹${amt.toStringAsFixed(0)}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: _amountPaid == amt
                                    ? const Color(0xFF185FA5)
                                    : Colors.black87,
                              )),
                        ),
                      )).toList(),
                    ),
                    const SizedBox(height: 16),

                    // Change / Due
                    if (_change > 0)
                      _infoRow(
                        context.tr('pay_return_change'),
                        '₹${_change.toStringAsFixed(2)}',
                        const Color(0xFFEAF3DE),
                        const Color(0xFF27500A),
                      ),
                    if (_due > 0 && _amountPaid < _totalAmount)
                      _infoRow(
                        context.tr('pay_amount_due'),
                        '₹${_due.toStringAsFixed(2)}',
                        const Color(0xFFFAECE7),
                        const Color(0xFF712B13),
                      ),
                  ] else ...[
                    // Full udhaar
                    _infoRow(
                      context.tr('pay_full_udhaar'),
                      '₹${_totalAmount.toStringAsFixed(2)}',
                      const Color(0xFFFAECE7),
                      const Color(0xFF712B13),
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Bill summary
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _summaryRow(context.tr('pay_items'),
                            '${(_bill['items'] as List).length}'),
                        _summaryRow(context.tr('bill_subtotal'),
                            '₹${(_bill['subtotal'] as num).toStringAsFixed(2)}'),
                        if ((_bill['total_gst'] as num) > 0)
                          _summaryRow(context.tr('pay_total_gst'),
                              '₹${(_bill['total_gst'] as num).toStringAsFixed(2)}'),
                        if ((_bill['discount'] as num) > 0)
                          _summaryRow(context.tr('bill_discount_label'),
                              '-₹${(_bill['discount'] as num).toStringAsFixed(2)}',
                              color: Colors.green),
                        const Divider(),
                        _summaryRow(context.tr('bill_total'),
                            '₹${_totalAmount.toStringAsFixed(2)}',
                            bold: true, color: const Color(0xFF185FA5)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                side: const BorderSide(color: Color(0xFF185FA5)),
              ),
              icon: const Icon(Icons.qr_code_2, color: Color(0xFF185FA5)),
              label: Text(context.tr('pay_show_qr'),
                  style: const TextStyle(color: Color(0xFF185FA5))),
              onPressed: () => showUpiQrSheet(
                context,
                amount: _totalAmount,
                note: (_bill['customer'] as Map?)?['name']?.toString(),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Confirm button
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            color: Colors.white,
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _saving ? null : _confirmPayment,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1D9E75),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: _saving
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(context.tr('pay_confirm'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<double> _quickAmounts() {
    final exact = _totalAmount;
    final round10 = (exact / 10).ceil() * 10.0;
    final round50 = (exact / 50).ceil() * 50.0;
    final round100 = (exact / 100).ceil() * 100.0;
    return {exact, round10, round50, round100}
        .toList()
      ..sort();
  }

  bool get _hasCustomer {
    final customer = _bill['customer'];
    return customer != null && (customer as Map)['id'] != null;
  }

  Widget _modeBtn(String mode, IconData icon, String label) {
    final active = _paymentMode == mode;
    final enabled = mode == 'udhaar' ? _hasCustomer : true;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (!enabled) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('⚠️ ${context.tr('pay_select_customer_udhaar')}'),
                backgroundColor: const Color(0xFF854F0B),
                duration: const Duration(seconds: 2),
              ),
            );
            return;
          }
          setState(() {
            _paymentMode = mode;
            if (mode == 'udhaar') _paidCtrl.text = '0';
            if (mode == 'cash' || mode == 'upi') {
              _paidCtrl.text = _totalAmount.toStringAsFixed(0);
            }
          });
        },
        child: Opacity(
          opacity: enabled ? 1.0 : 0.4,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: active ? const Color(0xFFE6F1FB) : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: active ? const Color(0xFF185FA5) : Colors.grey.shade200,
                width: active ? 1.5 : 1,
              ),
            ),
            child: Column(
              children: [
                Icon(icon,
                    color: active ? const Color(0xFF185FA5) : Colors.grey,
                    size: 22),
                const SizedBox(height: 4),
                Text(label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                      active ? FontWeight.w600 : FontWeight.normal,
                      color: active
                          ? const Color(0xFF185FA5)
                          : Colors.grey[700],
                    )),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, Color bg, Color fg) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: fg, fontSize: 14)),
          Text(value,
              style: TextStyle(
                  color: fg, fontSize: 16, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value,
      {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w600 : FontWeight.normal)),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
                  color: color)),
        ],
      ),
    );
  }
}