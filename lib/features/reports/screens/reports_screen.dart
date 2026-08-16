import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/database/db_helper.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _period = 'today';
  bool _loading = true;

  // Custom range
  DateTime? _customStart;
  DateTime? _customEnd;

  // Stats
  double _totalSales = 0;
  double _totalGst = 0;
  int _totalBills = 0;
  double _cashCollected = 0;
  double _upiCollected = 0;
  double _udhaarGiven = 0;
  double _totalExpenses = 0;
  double _cogs = 0; // cost of goods sold
  double _grossProfit = 0;
  double _netProfit = 0;

  // Top products
  List<Map<String, dynamic>> _topProducts = [];

  // Recent bills
  List<Map<String, dynamic>> _recentBills = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _dateFilter() {
    final now = DateTime.now();
    switch (_period) {
      case 'today':
        final d = DateFormat('yyyy-MM-dd').format(now);
        return "date(created_at) = '$d'";
      case 'week':
        final d = DateFormat('yyyy-MM-dd')
            .format(now.subtract(const Duration(days: 7)));
        return "date(created_at) >= '$d'";
      case 'month':
        final d = DateFormat('yyyy-MM-dd')
            .format(DateTime(now.year, now.month, 1));
        return "date(created_at) >= '$d'";
      case 'year':
        final d = DateFormat('yyyy-MM-dd').format(DateTime(now.year, 1, 1));
        return "date(created_at) >= '$d'";
      case 'custom':
        if (_customStart != null && _customEnd != null) {
          final s = DateFormat('yyyy-MM-dd').format(_customStart!);
          final e = DateFormat('yyyy-MM-dd').format(_customEnd!);
          return "date(created_at) >= '$s' AND date(created_at) <= '$e'";
        }
        return '1=1';
      default:
        return '1=1';
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final db = await DbHelper.instance.db;
    final filter = _dateFilter();
    final billFilter = filter.replaceAll('created_at', 'b.created_at');

    // Sales summary
    final sales = await db.rawQuery(
        "SELECT COALESCE(SUM(total_amount),0) as total, COALESCE(SUM(total_gst),0) as gst, COUNT(*) as count FROM bills WHERE $filter");

    // Payment mode breakdown
    final cash = await db.rawQuery(
        "SELECT COALESCE(SUM(amount_paid),0) as total FROM bills WHERE payment_mode='cash' AND $filter");
    final upi = await db.rawQuery(
        "SELECT COALESCE(SUM(amount_paid),0) as total FROM bills WHERE payment_mode='upi' AND $filter");
    final udhaar = await db.rawQuery(
        "SELECT COALESCE(SUM(amount_due),0) as total FROM bills WHERE $filter");

    // Expenses
    final expenses = await db.rawQuery(
        "SELECT COALESCE(SUM(amount),0) as total FROM expenses WHERE $filter");

    // Cost of goods sold (current purchase price × quantity sold)
    final cogsQ = await db.rawQuery(
        "SELECT COALESCE(SUM(COALESCE(p.purchase_price,0) * bi.quantity),0) as cogs "
            "FROM bill_items bi "
            "JOIN bills b ON bi.bill_id = b.id "
            "JOIN products p ON bi.product_id = p.id "
            "WHERE $billFilter");

    // Top selling products
    final topProducts = await db.rawQuery('''
      SELECT bi.product_name, 
             SUM(bi.quantity) as total_qty,
             SUM(bi.total) as total_amount
      FROM bill_items bi
      JOIN bills b ON bi.bill_id = b.id
      WHERE $billFilter
      GROUP BY bi.product_name
      ORDER BY total_amount DESC
      LIMIT 5
    ''');

    // Recent bills
    final recent = await db.rawQuery(
        "SELECT * FROM bills WHERE $filter ORDER BY created_at DESC LIMIT 10");

    if (mounted) {
      final totalSales = (sales.first['total'] as num?)?.toDouble() ?? 0;
      final totalGst = (sales.first['gst'] as num?)?.toDouble() ?? 0;
      final totalExpenses = (expenses.first['total'] as num?)?.toDouble() ?? 0;
      final cogs = (cogsQ.first['cogs'] as num?)?.toDouble() ?? 0;

      setState(() {
        _totalSales = totalSales;
        _totalGst = totalGst;
        _totalBills = (sales.first['count'] as int?) ?? 0;
        _cashCollected = (cash.first['total'] as num?)?.toDouble() ?? 0;
        _upiCollected = (upi.first['total'] as num?)?.toDouble() ?? 0;
        _udhaarGiven = (udhaar.first['total'] as num?)?.toDouble() ?? 0;
        _totalExpenses = totalExpenses;
        _cogs = cogs;
        // Profit = (sales excluding GST) − cost of goods − expenses
        _grossProfit = (totalSales - totalGst) - cogs;
        _netProfit = _grossProfit - totalExpenses;
        _topProducts = topProducts;
        _recentBills = recent;
        _loading = false;
      });
    }
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: (_customStart != null && _customEnd != null)
          ? DateTimeRange(start: _customStart!, end: _customEnd!)
          : DateTimeRange(
          start: now.subtract(const Duration(days: 7)), end: now),
    );
    if (range != null) {
      setState(() {
        _customStart = range.start;
        _customEnd = range.end;
        _period = 'custom';
      });
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Reports',
            style: TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Period selector (scrollable chips + custom range)
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final p in const [
                          'today',
                          'week',
                          'month',
                          'year',
                          'all'
                        ])
                          _periodChip(p),
                      ],
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: _pickCustomRange,
                  child: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: _period == 'custom'
                          ? const Color(0xFFE6F1FB)
                          : const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _period == 'custom'
                            ? const Color(0xFF185FA5)
                            : Colors.transparent,
                      ),
                    ),
                    child: const Icon(Icons.date_range,
                        size: 18, color: Color(0xFF185FA5)),
                  ),
                ),
              ],
            ),
          ),
          if (_period == 'custom' && _customStart != null)
            Container(
              color: Colors.white,
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                '${DateFormat('dd MMM').format(_customStart!)} – ${DateFormat('dd MMM yyyy').format(_customEnd!)}',
                style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF185FA5),
                    fontWeight: FontWeight.w600),
              ),
            ),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Sales summary grid
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 1.6,
                      children: [
                        _StatCard(
                          label: 'Total sales',
                          value: '₹${_fmt(_totalSales)}',
                          color: const Color(0xFFE6F1FB),
                          textColor: const Color(0xFF0C447C),
                          icon: Icons.trending_up_rounded,
                        ),
                        _StatCard(
                          label: 'Total bills',
                          value: '$_totalBills',
                          color: const Color(0xFFEAF3DE),
                          textColor: const Color(0xFF27500A),
                          icon: Icons.receipt_long_outlined,
                        ),
                        _StatCard(
                          label: 'GST collected',
                          value: '₹${_fmt(_totalGst)}',
                          color: const Color(0xFFEEEDFE),
                          textColor: const Color(0xFF3C3489),
                          icon: Icons.account_balance_outlined,
                        ),
                        _StatCard(
                          label: 'Net profit',
                          value: '₹${_fmt(_netProfit)}',
                          color: _netProfit >= 0
                              ? const Color(0xFFEAF3DE)
                              : const Color(0xFFFAECE7),
                          textColor: _netProfit >= 0
                              ? const Color(0xFF27500A)
                              : const Color(0xFF712B13),
                          icon: Icons.savings_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Profit report
                    const Text('Profit',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          _gstRow('Sales (excl. GST)',
                              _totalSales - _totalGst),
                          _gstRow('Cost of goods', _cogs),
                          const Divider(height: 12),
                          _gstRow('Gross profit', _grossProfit,
                              bold: true),
                          _gstRow('Expenses', _totalExpenses),
                          const Divider(height: 12),
                          _gstRow('Net profit', _netProfit, bold: true),
                        ],
                      ),
                    ),
                    if (_cogs == 0 && _totalSales > 0)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          'Tip: add purchase prices to products for accurate profit.',
                          style: TextStyle(
                              fontSize: 11, color: Colors.grey),
                        ),
                      ),
                    const SizedBox(height: 16),

                    // Payment breakdown
                    const Text('Payment breakdown',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          _payRow('Cash collected', _cashCollected,
                              Icons.money_rounded,
                              const Color(0xFF1D9E75)),
                          const Divider(height: 16),
                          _payRow('UPI collected', _upiCollected,
                              Icons.qr_code_rounded,
                              const Color(0xFF185FA5)),
                          const Divider(height: 16),
                          _payRow('Udhaar given', _udhaarGiven,
                              Icons.book_outlined,
                              const Color(0xFFA32D2D)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // GST summary
                    if (_totalGst > 0) ...[
                      const Text('GST summary',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            _gstRow('Taxable amount',
                                _totalSales - _totalGst),
                            const Divider(height: 12),
                            _gstRow('CGST (${_fmt(_totalGst / 2)})',
                                _totalGst / 2),
                            _gstRow('SGST (${_fmt(_totalGst / 2)})',
                                _totalGst / 2),
                            const Divider(height: 12),
                            _gstRow('Total GST', _totalGst, bold: true),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Top products
                    if (_topProducts.isNotEmpty) ...[
                      const Text('Top selling products',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics:
                          const NeverScrollableScrollPhysics(),
                          itemCount: _topProducts.length,
                          separatorBuilder: (_, __) =>
                          const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final p = _topProducts[i];
                            return ListTile(
                              leading: CircleAvatar(
                                radius: 16,
                                backgroundColor:
                                const Color(0xFFE6F1FB),
                                child: Text('${i + 1}',
                                    style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF185FA5),
                                        fontWeight: FontWeight.w700)),
                              ),
                              title: Text(p['product_name'] ?? '',
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500)),
                              subtitle: Text(
                                  '${(p['total_qty'] as num).toStringAsFixed(0)} units sold',
                                  style:
                                  const TextStyle(fontSize: 11)),
                              trailing: Text(
                                  '₹${_fmt((p['total_amount'] as num).toDouble())}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF185FA5))),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Recent bills
                    if (_recentBills.isNotEmpty) ...[
                      const Text('Recent bills',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics:
                          const NeverScrollableScrollPhysics(),
                          itemCount: _recentBills.length,
                          separatorBuilder: (_, __) =>
                          const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final b = _recentBills[i];
                            return ListTile(
                              title: Text(b['bill_number'] ?? '',
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500)),
                              subtitle: Text(
                                '${b['customer_name'] ?? 'Walk-in'} • ${_formatDate(b['created_at'] as String)}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              trailing: Column(
                                mainAxisAlignment:
                                MainAxisAlignment.center,
                                crossAxisAlignment:
                                CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '₹${_fmt((b['total_amount'] as num).toDouble())}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13),
                                  ),
                                  Container(
                                    padding:
                                    const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2),
                                    decoration: BoxDecoration(
                                      color: b['status'] == 'paid'
                                          ? const Color(0xFFEAF3DE)
                                          : const Color(0xFFFAEEDA),
                                      borderRadius:
                                      BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      b['status'] ?? '',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: b['status'] == 'paid'
                                            ? const Color(0xFF27500A)
                                            : const Color(0xFF633806),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _periodChip(String p) {
    const labels = {
      'today': 'Today',
      'week': 'This week',
      'month': 'This month',
      'year': 'This year',
      'all': 'All time',
    };
    final active = _period == p;
    return GestureDetector(
      onTap: () {
        setState(() => _period = p);
        _load();
      },
      child: Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFE6F1FB) : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? const Color(0xFF185FA5) : Colors.transparent,
          ),
        ),
        child: Text(
          labels[p]!,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w600 : FontWeight.normal,
            color: active ? const Color(0xFF185FA5) : Colors.grey[600],
          ),
        ),
      ),
    );
  }

  Widget _payRow(String label, double amt, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
        Text('₹${_fmt(amt)}',
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }

  Widget _gstRow(String label, double amt, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w600 : FontWeight.normal)),
          Text('₹${_fmt(amt)}',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w600 : FontWeight.normal)),
        ],
      ),
    );
  }

  String _fmt(double v) {
    final neg = v < 0;
    final a = v.abs();
    String s;
    if (a >= 100000) {
      s = '${(a / 100000).toStringAsFixed(1)}L';
    } else if (a >= 1000) {
      s = '${(a / 1000).toStringAsFixed(1)}K';
    } else {
      s = a.toStringAsFixed(0);
    }
    return neg ? '-$s' : s;
  }

  String _formatDate(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    return '${d.day}/${d.month}/${d.year}';
  }
}

// ─── Stat Card ────────────────────────────────────────────────────────────────
class _StatCard extends StatelessWidget {
  final String label, value;
  final Color color, textColor;
  final IconData icon;

  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.textColor,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, size: 18, color: textColor.withOpacity(0.7)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: textColor)),
              Text(label,
                  style: TextStyle(
                      fontSize: 11, color: textColor.withOpacity(0.8))),
            ],
          ),
        ],
      ),
    );
  }
}