import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/security/mpin_service.dart';
import '../main.dart';
import '../features/onboarding/screens/profile_screen.dart';
import '../features/onboarding/screens/splash_screen.dart';
import '../features/onboarding/screens/login_screen.dart';
import '../features/onboarding/screens/otp_screen.dart';
import '../features/onboarding/screens/shop_setup_screen.dart';
import '../features/onboarding/screens/mpin_screen.dart';
import '../features/dashboard/screens/dashboard_screen.dart';
import '../features/billing/screens/new_bill_screen.dart';
import '../features/billing/screens/payment_screen.dart';
import '../features/billing/screens/bill_success_screen.dart';
import '../features/billing/screens/bill_list_screen.dart';
import '../features/inventory/screens/inventory_screen.dart';
import '../features/inventory/screens/add_product_screen.dart';
import '../features/customers/screens/customers_screen.dart';
import '../features/customers/screens/customer_detail_screen.dart';
import '../features/reports/screens/reports_screen.dart';
import '../features/inventory/screens/excel_import_screen.dart';
import '../features/settings/screens/printer_settings_screen.dart';
import '../features/settings/screens/license_screen.dart';
import '../core/license/license_service.dart';
import '../core/supabase/supabase_bootstrap.dart';
import '../core/repositories/auth_repository.dart';
import '../features/settings/screens/gst_settings_screen.dart';
import '../features/expenses/screens/expenses_screen.dart';
import '../features/reports/screens/gst_report_screen.dart';
import '../features/restaurant/screens/restaurant_tables_screen.dart';
import '../features/settings/screens/language_screen.dart';
import '../features/customers/screens/customer_import_screen.dart';


final appRouter = GoRouter(
  initialLocation: '/splash',
  debugLogDiagnostics: false,
  redirect: (context, state) async {
    final loc = state.matchedLocation;

    // Splash screen handles its own timed navigation — never intercept it.
    if (loc == '/splash') return null;

    const authRoutes = {'/login', '/otp'};

    // Phase 2 auth gate. Only enforced when Supabase is actually configured
    // (SUPABASE_URL / SUPABASE_ANON_KEY set via --dart-define). Without it —
    // local dev, or any build that hasn't wired credentials — this falls
    // straight through to `authed = true`, reproducing the exact pre-Phase-2
    // behavior below. Billing must never be blocked by cloud auth being
    // unconfigured or unreachable.
    final authRequired = SupabaseBootstrap.isConfigured;
    final authed = !authRequired || AuthRepository.instance.hasSession;

    if (!authed) {
      return authRoutes.contains(loc) ? null : '/login';
    }

    final prefs = await SharedPreferences.getInstance();
    final shopName = prefs.getString('shop_name') ?? '';
    final mpinSet = await MpinService.instance.isSet();

    // Just finished login (or auth wasn't required) — send into the local
    // onboarding flow instead of leaving the user stranded on /login or /otp.
    if (authRoutes.contains(loc)) {
      if (shopName.isEmpty) return '/setup';
      if (!mpinSet) return '/mpin-setup';
      return '/';
    }

    // Always allow these screens
    final publicRoutes = ['/setup', '/mpin', '/mpin-setup'];
    if (publicRoutes.contains(loc)) return null;

    // No shop setup yet
    if (shopName.isEmpty) return '/setup';

    // No MPIN set yet
    if (!mpinSet) return '/mpin-setup';

    // All good — allow
    if (loc == '/billing/new') {
      final lic = await LicenseService.instance.check();
      if (!lic.canCreateBill) return '/license';
    }

    return null;
  },
  routes: [
    // ── Onboarding (no shell) ──────────────────────────────────────────
    GoRoute(path: '/splash',     builder: (_, __) => const SplashScreen()),
    GoRoute(path: '/login',      builder: (_, __) => const LoginScreen()),
    GoRoute(path: '/otp',        builder: (_, s) => OtpScreen(mobile: s.extra as String)),
    GoRoute(path: '/setup',      builder: (_, __) => const ShopSetupScreen()),
    GoRoute(path: '/mpin',       builder: (_, __) => const MpinScreen(isSetup: false)),
    GoRoute(path: '/mpin-setup', builder: (_, __) => const MpinScreen(isSetup: true)),

    // ── Billing flow (full screen, no bottom nav) ──────────────────────
    GoRoute(path: '/billing/new',     builder: (_, s) {
      final extra = s.extra as Map?;
      return NewBillScreen(
        tableId: extra?['tableId'] as int?,
        orderType: (extra?['orderType'] as String?) ?? 'retail',
      );
    }),
    GoRoute(path: '/billing/payment', builder: (_, s) => PaymentScreen(bill: s.extra)),
    GoRoute(path: '/billing/success', builder: (_, s) => BillSuccessScreen(bill: s.extra)),

    // ── Main shell with bottom nav ─────────────────────────────────────
    ShellRoute(
      builder: (ctx, state, child) => MainShell(child: child),
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const DashboardScreen(),
        ),
        GoRoute(
          path: '/bills',
          builder: (_, __) => const BillListScreen(),
        ),
        GoRoute(
          path: '/inventory',
          builder: (_, __) => const InventoryScreen(),
          routes: [
            GoRoute(
              path: 'add',
              builder: (_, s) => AddProductScreen(product: s.extra),
            ),
          ],
        ),
        GoRoute(
          path: '/customers',
          builder: (_, __) => const CustomersScreen(),
          routes: [
            GoRoute(
              path: ':id',
              builder: (_, s) => CustomerDetailScreen(
                customerId: int.parse(s.pathParameters['id']!),
              ),
            ),
          ],
        ),
        GoRoute(
          path: '/reports',
          builder: (_, __) => const ReportsScreen(),
        ),
        GoRoute(
          path: '/inventory/import',
          builder: (_, __) => const ExcelImportScreen(),
        ),
        GoRoute(
          path: '/printer',
          builder: (_, __) => const PrinterSettingsScreen(),
        ),
        GoRoute(
          path: '/profile',
          builder: (_, __) => const ProfileScreen(),
        ),
        GoRoute(
          path: '/license',
          builder: (_, __) => const LicenseScreen(),
        ),
        GoRoute(path: '/gst-settings', builder: (_, __) => const GstSettingsScreen()),
        GoRoute(path: '/expenses', builder: (_, __) => const ExpensesScreen()),
        GoRoute(path: '/gst-report', builder: (_, __) => const GstReportScreen()),
        GoRoute(path: '/restaurant/tables', builder: (_, __) => const RestaurantTablesScreen()),
        GoRoute(path: '/language', builder: (_, __) => const LanguageScreen()),
        GoRoute(
          path: '/customers-import',
          builder: (_, __) => const CustomerImportScreen(),
        ),
      ],
    ),
  ],
);