import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/login_screen.dart';
import 'package:field_sales/features/auth/presentation/pin_screen.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/features/auth/presentation/splash_screen.dart';
import 'package:field_sales/features/home/presentation/home_shell.dart';
import 'package:field_sales/features/home/presentation/today_screen.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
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
  static const sync = '/sync';

  static const Set<String> _gates = {splash, login, pinSetup, lock};
}

/// Pure redirect rule so it can be tested without a widget tree.
String? authRedirect(AuthState? state, String location) {
  final target = switch (state) {
    null => Routes.splash,
    SignedOut() => Routes.login,
    NeedsPin() => Routes.pinSetup,
    Locked() => Routes.lock,
    SignedIn() => Routes._gates.contains(location) ? Routes.today : null,
  };
  return target == location ? null : target;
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
    redirect: (context, state) =>
        authRedirect(session.value, state.matchedLocation),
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
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.today,
                builder: (context, state) => const TodayScreen(),
              ),
            ],
          ),
          _placeholderBranch(Routes.customers, (l10n) => l10n.navCustomers),
          _placeholderBranch(Routes.catalog, (l10n) => l10n.navCatalog),
          _placeholderBranch(Routes.orders, (l10n) => l10n.navOrders),
          _placeholderBranch(Routes.sync, (l10n) => l10n.navSync),
        ],
      ),
    ],
  );
});

StatefulShellBranch _placeholderBranch(
  String path,
  String Function(AppLocalizations) title,
) {
  return StatefulShellBranch(
    routes: [
      GoRoute(
        path: path,
        builder: (context, state) => PlaceholderScreen(title: title),
      ),
    ],
  );
}
