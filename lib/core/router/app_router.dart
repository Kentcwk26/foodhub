import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/login_screen.dart';
import '../../features/customer/ask_foodhub_screen.dart';
import '../../features/customer/cart_screen.dart';
import '../../features/customer/customer_menu_screen.dart';
import '../../features/customer/customer_qr_unavailable_screen.dart';
import '../../features/customer/my_orders_screen.dart';
import '../../features/customer/order_review_screen.dart';
import '../../features/staff/cash_drawer_screen.dart';
import '../../features/staff/customers_screen.dart';
import '../../features/staff/inventory_screen.dart';
import '../../features/staff/expenses_screen.dart';
import '../../features/staff/shift_closing_screen.dart';
import '../../features/staff/kitchen_screen.dart';
import '../../features/staff/menu_management_screen.dart';
import '../../features/staff/reports_screen.dart';
import '../../features/staff/reservations_screen.dart';
import '../../features/staff/settings_screen.dart';
import '../../features/staff/staff_management_screen.dart';
import '../../features/staff/staff_shell.dart';
import '../../features/staff/table_detail_screen.dart';
import '../../features/staff/tables_screen.dart';
import '../../features/staff/takeaway_screen.dart';
import '../../features/staff/transactions_screen.dart';
import '../../providers/providers.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(staffSessionProvider);
  return GoRouter(
    initialLocation: '/login',
    redirect: (context, state) {
      final path = state.uri.path;
      final customer = path == '/q' || path.startsWith('/q/');
      if (customer) return null;
      if (session == null && path != '/login') return '/login';
      if (session != null && path == '/login') return '/tables';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      ShellRoute(
        builder: (context, state, child) => StaffShell(child: child),
        routes: [
          GoRoute(
            path: '/tables',
            builder: (context, state) => const TablesScreen(),
          ),
          GoRoute(
            path: '/tables/:tableId',
            builder: (context, state) =>
                TableDetailScreen(tableId: state.pathParameters['tableId']!),
          ),
          GoRoute(
            path: '/reservations',
            builder: (context, state) => const ReservationsScreen(),
          ),
          GoRoute(
            path: '/kitchen',
            builder: (context, state) => const KitchenScreen(),
          ),
          GoRoute(
            path: '/cash-drawer',
            builder: (context, state) => const CashDrawerScreen(),
          ),
          GoRoute(
            path: '/transactions',
            builder: (context, state) => const TransactionsScreen(),
          ),
          GoRoute(
            path: '/takeaway',
            builder: (context, state) => const TakeawayScreen(),
          ),
          GoRoute(
            path: '/inventory',
            builder: (context, state) => const InventoryScreen(),
          ),
          GoRoute(
            path: '/suppliers',
            builder: (context, state) => const InventoryScreen(initialTab: 1),
          ),
          GoRoute(
            path: '/stock-movements',
            builder: (context, state) => const InventoryScreen(initialTab: 3),
          ),
          GoRoute(
            path: '/purchase-orders',
            builder: (context, state) => const InventoryScreen(initialTab: 2),
          ),
          GoRoute(
            path: '/expenses',
            builder: (context, state) => const ExpensesScreen(),
          ),
          GoRoute(
            path: '/waste',
            builder: (context, state) => const InventoryScreen(initialTab: 4),
          ),
          GoRoute(
            path: '/shift-closing',
            builder: (context, state) => const ShiftClosingScreen(),
          ),
          GoRoute(
            path: '/menu',
            builder: (context, state) => const MenuManagementScreen(),
          ),
          GoRoute(
            path: '/reports',
            builder: (context, state) => const ReportsScreen(),
          ),
          GoRoute(
            path: '/customers',
            builder: (context, state) => const CustomersScreen(),
          ),
          GoRoute(
            path: '/staff',
            builder: (context, state) => const StaffManagementScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/q',
        builder: (context, state) =>
            const CustomerQrUnavailableScreen.malformed(),
      ),
      GoRoute(
        path: '/q/:token',
        builder: (context, state) =>
            CustomerMenuScreen(token: state.pathParameters['token']!),
        routes: [
          GoRoute(
            path: 'cart',
            builder: (context, state) =>
                CartScreen(token: state.pathParameters['token']!),
          ),
          GoRoute(
            path: 'orders',
            builder: (context, state) =>
                MyOrdersScreen(token: state.pathParameters['token']!),
          ),
          GoRoute(
            path: 'orders/:orderId',
            builder: (context, state) => OrderReviewScreen(
              token: state.pathParameters['token']!,
              orderId: state.pathParameters['orderId']!,
            ),
          ),
          GoRoute(
            path: 'ask',
            builder: (context, state) =>
                AskFoodHubScreen(token: state.pathParameters['token']!),
          ),
        ],
      ),
    ],
  );
});
