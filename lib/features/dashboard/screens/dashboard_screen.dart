import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontFeature;
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/license/license_banner.dart';
import '../../../core/l10n/app_localizations.dart';

// ─── Design tokens (mirror lib/core/theme/app_theme.dart) ─────────────────────
const _brand = Color(0xFF185FA5);
const _brandDeep = Color(0xFF0E3A66);
const _brass = Color(0xFFD79A22);      // accent — weighing-scale brass
const _canvas = Color(0xFFF4F7FB);
const _ink = Color(0xFF14223A);
const _muted = Color(0xFF6B7280);
const _money = Color(0xFF1D9E75);
const _udhaar = Color(0xFFA9760F);     // brass-deep for the udhaar tile
const _alert = Color(0xFFC2410C);

const _numFont = 'SpaceGrotesk';

final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

/// Till-display style for pure ₹ / number strings only.
/// (Don't use on text that mixes in Hindi/Gujarati — SpaceGrotesk has no
/// Indic glyphs; Roboto fallback keeps the ₹ sign safe.)
TextStyle _num(double size,
    {Color color = _ink, FontWeight weight = FontWeight.w700}) =>
    TextStyle(
      fontFamily: _numFont,
      fontFamilyFallback: const ['Roboto'],
      fontSize: size,
      fontWeight: weight,
      letterSpacing: -0.5,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  double _todaySales = 0;
  int _todayBills = 0;
  double _totalUdhaar = 0;
  int _lowStockCount = 0;
  bool _loading = true;
  String _shopName = 'My Shop';
  // Phase 5: drives whether the 'Tables' quick action shows up.
  String _businessType = '';

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final prefs = await SharedPreferences.getInstance();
    final shopName = prefs.getString('shop_name') ?? 'My Shop';
    final businessType = prefs.getString('business_type') ?? '';

    final db = await DbHelper.instance.db;
    final today = DateTime.now();
    final todayStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

    final salesResult = await db.rawQuery(
      "SELECT COALESCE(SUM(total_amount),0) as total, COUNT(*) as count FROM bills WHERE date(created_at) = ?",
      [todayStr],
    );
    final udhaarResult = await db.rawQuery(
      "SELECT COALESCE(SUM(total_due),0) as total FROM customers",
    );
    final lowStock = await db.rawQuery(
      "SELECT COUNT(*) as count FROM products WHERE stock <= low_stock_alert AND stock > 0 AND is_active = 1",
    );

    if (mounted) {
      setState(() {
        _shopName = shopName;
        _businessType = businessType;
        _todaySales = (salesResult.first['total'] as num?)?.toDouble() ?? 0;
        _todayBills = (salesResult.first['count'] as int?) ?? 0;
        _totalUdhaar = (udhaarResult.first['total'] as num?)?.toDouble() ?? 0;
        _lowStockCount = (lowStock.first['count'] as int?) ?? 0;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _canvas,
      appBar: AppBar(
        titleSpacing: 16,
        title: Text(_shopName,
            style: const TextStyle(
                fontWeight: FontWeight.w700, color: _ink, fontSize: 18)),
        backgroundColor: _canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: _ink),
            onPressed: () {
              setState(() => _loading = true);
              _loadStats();
            },
          ),
          GestureDetector(
            onTap: () => context.push('/profile'),
            child: const CircleAvatar(
              radius: 16,
              backgroundColor: Color(0xFFE6F1FB),
              child: Icon(Icons.person, size: 18, color: _brand),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
        onRefresh: _loadStats,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LicenseBanner(),

              // ── Hero: today's galla ──
              _TodayHero(
                date: _formatDate(DateTime.now()),
                sales: _inr.format(_todaySales),
                bills: _todayBills,
              ),
              const SizedBox(height: 14),

              // ── Secondary watch tiles ──
              Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      label: context.tr('dash_udhaar_due'),
                      value: _inr.format(_totalUdhaar),
                      icon: Icons.account_balance_wallet_outlined,
                      accent: _udhaar,
                      moneyValue: true,
                      onTap: () => context.go('/customers'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MiniStat(
                      label: context.tr('dash_low_stock'),
                      value: '$_lowStockCount ${context.tr('dash_items')}',
                      icon: Icons.inventory_2_outlined,
                      accent: _alert,
                      onTap: () => context.go('/inventory'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 26),
              _SectionTitle(context.tr('dash_quick_actions')),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 2.5,
                children: [
                  _ActionTile(
                    label: context.tr('dash_new_bill'),
                    icon: Icons.add_shopping_cart_rounded,
                    primary: true,
                    onTap: () => context.push('/billing/new'),
                  ),
                  _ActionTile(
                    label: context.tr('dash_add_product'),
                    icon: Icons.add_box_outlined,
                    onTap: () => context.go('/inventory/add'),
                  ),
                  _ActionTile(
                    label: context.tr('dash_udhaar_book'),
                    icon: Icons.menu_book_outlined,
                    onTap: () => context.go('/customers'),
                  ),
                  _ActionTile(
                    label: context.tr('dash_day_report'),
                    icon: Icons.insights_outlined,
                    onTap: () => context.go('/reports'),
                  ),
                  _ActionTile(
                    label: context.tr('dash_expenses'),
                    icon: Icons.account_balance_wallet_outlined,
                    onTap: () => context.push('/expenses'),
                  ),
                  // Phase 5: restaurant-only entry point to the table/order
                  // billing flow. Every other vertical's grid is unchanged.
                  if (_businessType == 'Restaurant')
                    _ActionTile(
                      label: 'Tables',
                      icon: Icons.table_restaurant_outlined,
                      onTap: () => context.push('/restaurant/tables'),
                    ),
                ],
              ),

              const SizedBox(height: 26),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _SectionTitle(context.tr('dash_recent_bills')),
                  TextButton(
                    onPressed: () => context.go('/bills'),
                    style: TextButton.styleFrom(
                      foregroundColor: _brand,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 0),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(context.tr('dash_view_all'),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const _RecentBills(),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime d) {
    const months = [
      'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'
    ];
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';
  }
}

// ─── Hero: today's sales ──────────────────────────────────────────────────────
class _TodayHero extends StatelessWidget {
  final String date, sales;
  final int bills;
  const _TodayHero({required this.date, required this.sales, required this.bills});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const RadialGradient(
          center: Alignment.topRight,
          radius: 1.2,
          colors: [Color(0xFF2A78C2), _brand, _brandDeep],
          stops: [0, 0.38, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: _brandDeep.withOpacity(0.45),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Signature: thin brass rule across the top.
          Positioned(
            top: 0,
            left: 22,
            right: 22,
            child: Container(
              height: 3,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: const LinearGradient(colors: [
                  Color(0x00D79A22),
                  _brass,
                  _brass,
                  Color(0x00D79A22),
                ], stops: [0, 0.3, 0.7, 1]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(date,
                    style: TextStyle(
                        fontSize: 12.5, color: Colors.white.withOpacity(0.75))),
                const SizedBox(height: 14),
                Text(context.tr('dash_todays_sales'),
                    style: TextStyle(
                        fontSize: 11.5,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withOpacity(0.8))),
                const SizedBox(height: 4),
                Text(sales, style: _num(38, color: Colors.white)),
                const SizedBox(height: 14),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.receipt_long_rounded,
                          size: 15, color: Colors.white),
                      const SizedBox(width: 6),
                      Text('$bills ${context.tr('dash_bills_suffix')}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Secondary watch tile ─────────────────────────────────────────────────────
class _MiniStat extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;
  final bool moneyValue; // render value in the till-number font
  const _MiniStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    required this.onTap,
    this.moneyValue = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(height: 10),
              Text(value,
                  style: moneyValue
                      ? _num(18, color: _ink)
                      : const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                      fontFeatures: [FontFeature.tabularFigures()])),
              const SizedBox(height: 2),
              Text(label,
                  style: const TextStyle(fontSize: 12, color: _muted)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Quick action tile ────────────────────────────────────────────────────────
class _ActionTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool primary;
  final VoidCallback onTap;
  const _ActionTile({
    required this.label,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = primary ? Colors.white : _brand;
    return Material(
      color: primary ? _brand : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: primary
                ? null
                : Border.all(color: const Color(0xFFE6E9EE)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: primary
                      ? Colors.white.withOpacity(0.18)
                      : const Color(0xFFE6F1FB),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: fg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: primary ? Colors.white : _ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Section title ────────────────────────────────────────────────────────────
class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: const TextStyle(
            fontSize: 16, fontWeight: FontWeight.w700, color: _ink));
  }
}

// ─── Recent bills ─────────────────────────────────────────────────────────────
class _RecentBills extends StatefulWidget {
  const _RecentBills();

  @override
  State<_RecentBills> createState() => _RecentBillsState();
}

class _RecentBillsState extends State<_RecentBills> {
  List<Map<String, dynamic>> _bills = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await DbHelper.instance.db;
    final result =
    await db.rawQuery("SELECT * FROM bills ORDER BY created_at DESC LIMIT 5");
    if (mounted) setState(() => _bills = result);
  }

  @override
  Widget build(BuildContext context) {
    if (_bills.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(
          children: [
            Icon(Icons.receipt_long_outlined,
                size: 34, color: Colors.grey.shade300),
            const SizedBox(height: 10),
            Text(context.tr('dash_no_bills'),
                style: const TextStyle(
                    fontWeight: FontWeight.w600, color: _ink)),
            const SizedBox(height: 3),
            Text(context.tr('dash_make_first_bill'),
                style: const TextStyle(fontSize: 12.5, color: _muted)),
          ],
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: List.generate(_bills.length, (i) {
          final b = _bills[i];
          final name = (b['customer_name'] as String?)?.trim();
          final display =
          (name == null || name.isEmpty) ? context.tr('dash_walkin') : name;
          final paid = b['status'] == 'paid';
          return Column(
            children: [
              ListTile(
                contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                leading: CircleAvatar(
                  radius: 19,
                  backgroundColor: const Color(0xFFE6F1FB),
                  child: Text(
                    display[0].toUpperCase(),
                    style: const TextStyle(
                        color: _brand, fontWeight: FontWeight.w700),
                  ),
                ),
                title: Text(display,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14, color: _ink)),
                subtitle: Text(b['bill_number'] ?? '',
                    style: const TextStyle(fontSize: 12, color: _muted)),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_inr.format((b['total_amount'] as num?) ?? 0),
                        style: _num(14, color: _ink)),
                    const SizedBox(height: 3),
                    _StatusPill(paid: paid, label: b['status'] ?? ''),
                  ],
                ),
                onTap: () => context.go('/bills'),
              ),
              if (i != _bills.length - 1)
                const Divider(height: 1, indent: 64, endIndent: 14),
            ],
          );
        }),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final bool paid;
  final String label;
  const _StatusPill({required this.paid, required this.label});

  @override
  Widget build(BuildContext context) {
    final color = paid ? _money : _udhaar;
    final text = label.isEmpty
        ? (paid ? context.tr('status_paid') : context.tr('status_due'))
        : _statusText(context, label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 10.5, fontWeight: FontWeight.w700, color: color)),
    );
  }

  String _statusText(BuildContext c, String s) {
    switch (s.toLowerCase()) {
      case 'paid':
        return c.tr('status_paid');
      case 'partial':
        return c.tr('status_partial');
      case 'unpaid':
        return c.tr('status_unpaid');
      default:
        return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
    }
  }
}