import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../l10n/strings_ar.dart';
import 'screens/customer_detail_screen.dart';
import 'screens/customer_statement_screen.dart';
import 'screens/customers_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/new_invoice_screen.dart';
import 'screens/products_screen.dart';
import 'screens/record_payment_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/settings_screen.dart';

/// التنقل (المرحلة 3 — خريطة المسارات §5 من تحليل المرحلة الأولى).
///
/// 4 تبويبات سفلية عبر [StatefulShellRoute.indexedStack]، والباقي مسارات
/// علوية تُدفع فوق الشريط.

GoRouter buildRouter() {
  return GoRouter(
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          const titles = [
            StringsAr.dashboard,
            StringsAr.customers,
            StringsAr.products,
            StringsAr.reports,
          ];
          return Scaffold(
            appBar: AppBar(
              title: Text(titles[navigationShell.currentIndex]),
              actions: [
                IconButton(
                  icon: const Icon(Icons.settings),
                  tooltip: StringsAr.settings,
                  onPressed: () => context.push('/settings'),
                ),
              ],
            ),
            body: navigationShell,
            bottomNavigationBar: NavigationBar(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: navigationShell.goBranch,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: StringsAr.dashboard,
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outlined),
                  selectedIcon: Icon(Icons.people),
                  label: StringsAr.customers,
                ),
                NavigationDestination(
                  icon: Icon(Icons.inventory_2_outlined),
                  selectedIcon: Icon(Icons.inventory_2),
                  label: StringsAr.products,
                ),
                NavigationDestination(
                  icon: Icon(Icons.bar_chart_outlined),
                  selectedIcon: Icon(Icons.bar_chart),
                  label: StringsAr.reports,
                ),
              ],
            ),
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/customers',
                builder: (context, state) => const CustomersScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/products',
                builder: (context, state) => const ProductsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/reports',
                builder: (context, state) => const ReportsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/customers/:id',
        builder: (context, state) => CustomerDetailScreen(
          customerId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/customers/:id/invoice/new',
        builder: (context, state) => NewInvoiceScreen(
          customerId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/customers/:id/payment/new',
        builder: (context, state) => RecordPaymentScreen(
          customerId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/reports/customer/:id',
        builder: (context, state) => CustomerStatementScreen(
          customerId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  );
}
