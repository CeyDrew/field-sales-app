import 'package:field_sales/core/device/scanner_screen.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/login_screen.dart';
import 'package:field_sales/features/auth/presentation/pin_screen.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/features/auth/presentation/splash_screen.dart';
import 'package:field_sales/features/catalog/presentation/catalog_screen.dart';
import 'package:field_sales/features/customers/presentation/customer_detail_screen.dart';
import 'package:field_sales/features/customers/presentation/customers_screen.dart';
import 'package:field_sales/features/deliveries/presentation/deliveries_screen.dart';
import 'package:field_sales/features/deliveries/presentation/delivery_detail_screen.dart';
import 'package:field_sales/features/deliveries/presentation/proof_screen.dart';
import 'package:field_sales/features/home/presentation/home_shell.dart';
import 'package:field_sales/features/home/presentation/settings_screen.dart';
import 'package:field_sales/features/home/presentation/today_screen.dart';
import 'package:field_sales/features/map/presentation/map_screen.dart';
import 'package:field_sales/features/orders/presentation/cart_screen.dart';
import 'package:field_sales/features/orders/presentation/order_detail_screen.dart';
import 'package:field_sales/features/orders/presentation/orders_screen.dart';
import 'package:field_sales/features/sync/presentation/sync_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const pinSetup = '/pin-setup';
  static const lock = '/lock';
  static const today = '/today';
  static const customers = '/customers';
  static const catalog = '/catalog';
  static const orders = '/orders';
  static const deliveries = '/deliveries';
  static const map = '/map';
  static const sync = '/sync';
  static const scan = '/scan';

  static const Set<String> _gates = {splash, login, pinSetup, lock};
  static const List<String> _salesOnly = [customers, catalog, orders];
}

/// Shell branches in a fixed order; the shell shows a role's subset.
enum AppTab { today, customers, catalog, orders, deliveries, map, sync }

/// Pure redirect rule so it can be tested without a widget tree.
///
/// A deep link that hits a gate (locked, signed out) is carried along as
/// `?from=` and opened once the gate is passed.
String? authRedirect(AuthState? state, Uri uri) {
  final location = uri.path;
  final onGate = Routes._gates.contains(location);
  final from = onGate
      ? uri.queryParameters['from']
      : (location == Routes.today ? null : uri.toString());
  String gate(String path) => from == null
      ? path
      : Uri(path: path, queryParameters: {'from': from}).toString();

  final target = switch (state) {
    null => gate(Routes.splash),
    SignedOut() => gate(Routes.login),
    NeedsPin() => gate(Routes.pinSetup),
    Locked() => gate(Routes.lock),
    SignedIn(:final user) when onGate =>
      from ?? (user.isDriver ? Routes.deliveries : Routes.today),
    SignedIn(:final user)
        when user.isDriver && Routes._salesOnly.any(location.startsWith) =>
      Routes.deliveries,
    SignedIn(:final user)
        when !user.isDriver && location.startsWith(Routes.deliveries) =>
      Routes.today,
    SignedIn() => null,
  };
  if (target == null || Uri.parse(target).path == location) return null;
  return target;
}

final routerProvider = Provider<GoRouter>((ref) {
  final session = ValueNotifier<AuthState?>(
    ref.read(sessionControllerProvider).value,
  );
  ref
    ..listen(
      sessionControllerProvider,
      (_, next) => session.value = next.value,
    )
    ..onDispose(session.dispose);

  return GoRouter(
    initialLocation: Routes.today,
    refreshListenable: session,
    redirect: (context, state) => authRedirect(session.value, state.uri),
    routes: [
      GoRoute(
        path: Routes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: Routes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: Routes.pinSetup,
        builder: (context, state) => const PinScreen(mode: PinMode.setup),
      ),
      GoRoute(
        path: Routes.lock,
        builder: (context, state) => const PinScreen(mode: PinMode.unlock),
      ),
      GoRoute(
        path: Routes.scan,
        builder: (context, state) => const ScannerScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(navigationShell: shell),
        branches: [
          for (final tab in AppTab.values)
            StatefulShellBranch(routes: [_routeFor(tab)]),
        ],
      ),
    ],
  );
});

int _id(GoRouterState state, String name) =>
    int.parse(state.pathParameters[name]!);

GoRoute _routeFor(AppTab tab) => switch (tab) {
  AppTab.today => GoRoute(
    path: Routes.today,
    builder: (context, state) => const TodayScreen(),
    routes: [
      GoRoute(
        path: 'settings',
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  ),
  AppTab.customers => GoRoute(
    path: Routes.customers,
    builder: (context, state) => const CustomersScreen(),
    routes: [
      GoRoute(
        path: ':id',
        builder: (context, state) =>
            CustomerDetailScreen(customerId: _id(state, 'id')),
        routes: [
          GoRoute(
            path: 'order',
            builder: (context, state) =>
                CartScreen(customerId: _id(state, 'id')),
          ),
        ],
      ),
    ],
  ),
  AppTab.catalog => GoRoute(
    path: Routes.catalog,
    builder: (context, state) => const CatalogScreen(),
  ),
  AppTab.orders => GoRoute(
    path: Routes.orders,
    builder: (context, state) => const OrdersScreen(),
    routes: [
      GoRoute(
        path: ':localId',
        builder: (context, state) =>
            OrderDetailScreen(localId: _id(state, 'localId')),
      ),
    ],
  ),
  AppTab.deliveries => GoRoute(
    path: Routes.deliveries,
    builder: (context, state) => const DeliveriesScreen(),
    routes: [
      GoRoute(
        path: ':id',
        builder: (context, state) =>
            DeliveryDetailScreen(deliveryId: _id(state, 'id')),
        routes: [
          GoRoute(
            path: 'proof',
            builder: (context, state) =>
                ProofScreen(deliveryId: _id(state, 'id')),
          ),
        ],
      ),
    ],
  ),
  AppTab.map => GoRoute(
    path: Routes.map,
    builder: (context, state) => const MapScreen(),
  ),
  AppTab.sync => GoRoute(
    path: Routes.sync,
    builder: (context, state) => const SyncScreen(),
  ),
};
