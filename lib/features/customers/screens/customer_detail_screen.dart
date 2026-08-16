import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/l10n/app_localizations.dart';
import './customer_statement.dart';

class CustomerDetailScreen extends StatefulWidget {
  final int customerId;
  const CustomerDetailScreen({super.key, required this.customerId});

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  Map<String, dynamic>? _customer;
  List<Map<String, dynamic>> _ledger = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await DbHelper.instance.db;

    final customers = await db.rawQuery(
        "SELECT * FROM customers WHERE id = ?", [widget.customerId]);
    if (customers.isEmpty) return;

    // Ledger: bills + payments combined
    final bills = await db.rawQuery(
        "SELECT bill_number as ref, total_amount as amount, status, created_at, 'bill' as type FROM bills WHERE customer_id = ? ORDER BY created_at DESC",
        [widget.customerId]);

    final payments = await db.rawQuery(
        "SELECT notes as ref, amount, 'received' as status, created_at, 'payment' as type FROM payments WHERE customer_id = ? AND type = 'payment' ORDER BY created_at DESC",
        [widget.customerId]);

    final ledger = [...bills, ...payments];
    ledger.sort((a, b) =>
        (b['created_at'] as String).compareTo(a['created_at'] as String));

    if (mounted) {
      setState(() {
        _customer = customers.first;
        _ledger = ledger;
        _loading = false;
      });
    }
  }

  Future<void> _recordPayment() async {
    final amtCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(context.tr('cust_record_payment_title')),
        content: TextField(
          controller: amtCtrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(
            labelText: '${context.tr('pay_amount_received')} (₹)',
            prefixText: '₹ ',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(context.tr('common_cancel'))),
          ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: Text(context.tr('common_save'))),
        ],
      ),
    );

    if (confirmed != true) return;
    final amt = double.tryParse(amtCtrl.text);
    if (amt == null || amt <= 0) return;

    final db = await DbHelper.instance.db;

    // Record payment ('Cash received' kept as a stable internal value;
    // it is shown translated in the ledger via cust_cash_received)
    await db.insert('payments', {
      'customer_id': widget.customerId,
      'amount': amt,
      'type': 'payment',
      'notes': 'Cash received',
      'created_at': DateTime.now().toIso8601String(),
    });

    // Allocate this payment across the customer's OPEN bills, oldest first,
    // so each bill's status / amount_due stays in sync with the khata.
    // Without this, a bill stays "unpaid" even after the udhaar is cleared.
    double remaining = amt;
    final openBills = await db.rawQuery(
      "SELECT id, total_amount, amount_paid, amount_due FROM bills "
          "WHERE customer_id = ? AND status != 'paid' ORDER BY created_at ASC",
      [widget.customerId],
    );
    for (final bill in openBills) {
      if (remaining <= 0) break;
      final total = (bill['total_amount'] as num).toDouble();
      final paid = (bill['amount_paid'] as num?)?.toDouble() ?? 0;
      final due = (bill['amount_due'] as num?)?.toDouble() ?? (total - paid);
      if (due <= 0) continue;
      final applied = remaining >= due ? due : remaining;
      final newDue = due - applied;
      await db.update(
        'bills',
        {
          'amount_paid': paid + applied,
          'amount_due': newDue,
          'status': newDue <= 0 ? 'paid' : 'partial',
        },
        where: 'id = ?',
        whereArgs: [bill['id']],
      );
      remaining -= applied;
    }

    // Update customer due (khata aggregate)
    await db.rawUpdate(
        "UPDATE customers SET total_due = MAX(0, total_due - ?) WHERE id = ?",
        [amt, widget.customerId]);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            '₹${amt.toStringAsFixed(0)} ${context.tr('cust_payment_recorded')}'),
        backgroundColor: const Color(0xFF1D9E75),
      ),
    );
    _load();
  }

  Future<void> _sendWhatsAppReminder() async {
    final mobile = _customer?['mobile'] as String?;
    final due = (_customer?['total_due'] as num?)?.toDouble() ?? 0;
    final name = _customer?['name'] ?? '';

    // Localized template with {name}/{due} placeholders (keeps word order
    // correct per language). Set all 3 values to English to revert.
    final body = context
        .tr('cust_wa_reminder')
        .replaceAll('{name}', name.toString())
        .replaceAll('{due}', due.toStringAsFixed(0));
    final msg = Uri.encodeComponent(body);

    final url = mobile != null && mobile.isNotEmpty
        ? 'https://wa.me/91$mobile?text=$msg'
        : 'https://wa.me/?text=$msg';

    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final c = _customer!;
    final due = (c['total_due'] as num?)?.toDouble() ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(c['name'],
            style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.description_outlined),
            tooltip: context.tr('cust_share_statement'),
            onPressed: () => shareCustomerStatement(context, widget.customerId),
          ),
        ],
      ),
      body: Column(
        children: [
          // Customer card
          Container(
            width: double.infinity,
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: const Color(0xFFE6F1FB),
                  child: Text(
                    c['name'].toString().substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF185FA5)),
                  ),
                ),
                const SizedBox(height: 8),
                Text(c['name'],
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
                if (c['mobile'] != null && c['mobile'].toString().isNotEmpty)
                  Text(c['mobile'],
                      style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                const SizedBox(height: 16),

                // Stats row
                Row(
                  children: [
                    Expanded(
                      child: _statBox(
                        '${context.tr('bill_total')} ${context.tr('cust_due_word')}',
                        '₹${due.toStringAsFixed(0)}',
                        due > 0
                            ? const Color(0xFFFAECE7)
                            : const Color(0xFFEAF3DE),
                        due > 0
                            ? const Color(0xFF712B13)
                            : const Color(0xFF27500A),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _statBox(
                        '${context.tr('bill_total')} ${context.tr('bills_count_word')}',
                        _ledger
                            .where((l) => l['type'] == 'bill')
                            .length
                            .toString(),
                        const Color(0xFFE6F1FB),
                        const Color(0xFF0C447C),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Action buttons
                Row(children: [
                  if (due > 0) ...[
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF25D366),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.chat_rounded, size: 16),
                        label: Text(context.tr('cust_remind'),
                            style: const TextStyle(fontSize: 13)),
                        onPressed: _sendWhatsAppReminder,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF185FA5),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.add, size: 16),
                      label: Text(context.tr('cust_record_payment'),
                          style: const TextStyle(fontSize: 13)),
                      onPressed: _recordPayment,
                    ),
                  ),
                ]),
              ],
            ),
          ),

          // Ledger
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(context.tr('cust_txn_history'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 8),

          Expanded(
            child: _ledger.isEmpty
                ? Center(
                child: Text(context.tr('cust_no_txn'),
                    style: const TextStyle(color: Colors.grey)))
                : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              itemCount: _ledger.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final entry = _ledger[i];
                final isBill = entry['type'] == 'bill';
                final amt =
                (entry['amount'] as num).toDouble();

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36, height: 36,
                        decoration: BoxDecoration(
                          color: isBill
                              ? const Color(0xFFFAECE7)
                              : const Color(0xFFEAF3DE),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          isBill
                              ? Icons.receipt_long_outlined
                              : Icons.payments_outlined,
                          size: 18,
                          color: isBill
                              ? const Color(0xFF712B13)
                              : const Color(0xFF27500A),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            Text(
                              isBill
                                  ? (entry['ref']?.toString() ?? '')
                                  : context.tr('cust_cash_received'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 13),
                            ),
                            Text(
                              _formatDate(
                                  entry['created_at'] as String),
                              style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey[500]),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        isBill
                            ? '-₹${amt.toStringAsFixed(0)}'
                            : '+₹${amt.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isBill
                              ? const Color(0xFFA32D2D)
                              : const Color(0xFF1D9E75),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _statBox(String label, String value, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(10)),
      child: Column(
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w700, color: fg)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11, color: fg)),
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