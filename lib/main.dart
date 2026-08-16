import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'routes/app_router.dart';
import 'features/billing/providers/billing_provider.dart';
import 'features/inventory/providers/inventory_provider.dart';
import 'features/customers/providers/customers_provider.dart';
import 'features/dashboard/providers/dashboard_provider.dart';
import 'features/reports/providers/reports_provider.dart';
import 'core/license/license_service.dart';
import 'core/l10n/app_localizations.dart';
import 'core/l10n/locale_controller.dart';
import 'core/supabase/supabase_bootstrap.dart';
import 'package:flutter/services.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Soft-init: no-ops if SUPABASE_URL/SUPABASE_ANON_KEY aren't provided via
  // --dart-define, and never throws — the app must keep working fully
  // offline regardless of Supabase's presence or reachability. See
  // core/supabase/supabase_bootstrap.dart for details.
  await SupabaseBootstrap.init();
  await loadSavedLocale(); // open in saved language (default English)
  runApp(const BillEasyApp());
}

class BillEasyApp extends StatelessWidget {
  const BillEasyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => BillingProvider()),
        ChangeNotifierProvider(create: (_) => InventoryProvider()),
        ChangeNotifierProvider(create: (_) => CustomersProvider()),
        ChangeNotifierProvider(create: (_) => DashboardProvider()),
        ChangeNotifierProvider(create: (_) => ReportsProvider()),
      ],
      child: ValueListenableBuilder<Locale>(
        valueListenable: localeController,
        builder: (context, locale, _) {
          return MaterialApp.router(
            title: 'BillEasy',
            debugShowCheckedModeBanner: false,
            routerConfig: appRouter,
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: ThemeData(
              colorSchemeSeed: const Color(0xFF185FA5),
              useMaterial3: true,
              appBarTheme: const AppBarTheme(
                backgroundColor: Colors.white,
                foregroundColor: Color(0xFF1A1A1A),
                elevation: 0,
                surfaceTintColor: Colors.transparent,
              ),
              scaffoldBackgroundColor: const Color(0xFFF5F5F5),
              bottomNavigationBarTheme: const BottomNavigationBarThemeData(
                backgroundColor: Colors.white,
                selectedItemColor: Color(0xFF185FA5),
                unselectedItemColor: Color(0xFF9E9E9E),
                type: BottomNavigationBarType.fixed,
                elevation: 8,
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Replace your existing `MainShell` + `_MainShellState` in main.dart with the
// classes below, and add the `_NavItem` widget at the bottom.
//
// Requires (already in your main.dart): material, services, go_router,
// app_localizations (for context.tr), and core/license/license_service.
//
// Back-button behaviour:
//   • On a pushed screen (profile, detail, etc.) → back pops normally.
//   • On a root tab → first back shows "Press back again to exit", second
//     back within 2s closes the app.
// ─────────────────────────────────────────────────────────────────────────────

class MainShell extends StatefulWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  // Four destinations around the centre "New Bill" action.
  // To keep Reports instead of Stock, swap '/inventory' → '/reports' here
  // AND change the matching _NavItem (icon + label) below.
  static const _paths = ['/', '/bills', '/inventory', '/customers'];

  int _currentIndex = 0;
  DateTime? _lastBack;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final loc = GoRouterState.of(context).matchedLocation;
    final idx = _paths.indexWhere((p) => p == loc);
    if (idx >= 0 && idx != _currentIndex) {
      setState(() => _currentIndex = idx);
    }
  }

  void _go(int idx) {
    setState(() => _currentIndex = idx);
    context.go(_paths[idx]);
  }

  void _handleBack() {
    final router = GoRouter.of(context);

    // If there's a pushed route to return to, just pop it (normal back).
    if (router.canPop()) {
      router.pop();
      return;
    }

    // Otherwise we're at a root tab → require a second back within 2s to exit.
    final now = DateTime.now();
    if (_lastBack == null ||
        now.difference(_lastBack!) > const Duration(seconds: 2)) {
      _lastBack = now;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(context.tr('press_back_again')),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ));
    } else {
      SystemNavigator.pop(); // close the app
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        body: widget.child,

        // ── Centre-docked "New Bill" action ──
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: SizedBox(
          height: 60,
          width: 60,
          child: FloatingActionButton(
            onPressed: () => _guardedNewBill(context),
            backgroundColor: const Color(0xFF185FA5),
            foregroundColor: Colors.white,
            elevation: 4,
            // Thin brass ring ties it to the new UI direction.
            // Remove the `side:` for a plain blue button.
            shape: const CircleBorder(
              side: BorderSide(color: Color(0xFFD79A22), width: 2.5),
            ),
            child: const Icon(Icons.add_shopping_cart_rounded, size: 26),
          ),
        ),

        // ── Notched bottom bar ──
        bottomNavigationBar: BottomAppBar(
          color: Colors.white,
          surfaceTintColor: Colors.white,
          shadowColor: Colors.black.withOpacity(0.15),
          elevation: 12,
          height: 66,
          padding: EdgeInsets.zero,
          shape: const CircularNotchedRectangle(),
          notchMargin: 8,
          child: Row(
            children: [
              Expanded(
                child: _NavItem(
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home,
                  label: context.tr('nav_home'),
                  selected: _currentIndex == 0,
                  onTap: () => _go(0),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.receipt_long_outlined,
                  activeIcon: Icons.receipt_long,
                  label: context.tr('nav_bills'),
                  selected: _currentIndex == 1,
                  onTap: () => _go(1),
                ),
              ),
              const SizedBox(width: 80), // gap for the FAB notch
              Expanded(
                child: _NavItem(
                  icon: Icons.inventory_2_outlined,
                  activeIcon: Icons.inventory_2,
                  label: context.tr('nav_stock'),
                  selected: _currentIndex == 2,
                  onTap: () => _go(2),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.people_outline,
                  activeIcon: Icons.people,
                  label: context.tr('nav_customers'),
                  selected: _currentIndex == 3,
                  onTap: () => _go(3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _guardedNewBill(BuildContext context) async {
    final info = await LicenseService.instance.check();
    if (info.canCreateBill) {
      if (context.mounted) context.push('/billing/new');
      return;
    }
    if (!context.mounted) return;
    final activate = info.needsActivation;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(activate ? 'Activate to start billing' : 'Subscription expired'),
        content: Text(activate
            ? 'This app needs to be activated before you can create bills.'
            : 'Your subscription has expired. Renew to create new bills.\n\n'
            'You can still view and print your existing bills.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Close')),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogCtx);
              context.push('/license');
            },
            child: Text(activate ? 'Activate' : 'Renew'),
          ),
        ],
      ),
    );
  }
}

// ─── Bottom-bar destination ───────────────────────────────────────────────────
class _NavItem extends StatelessWidget {
  final IconData icon, activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const sel = Color(0xFF185FA5);
    const unsel = Color(0xFF9E9E9E);
    final color = selected ? sel : unsel;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 66,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? activeIcon : icon, size: 23, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
