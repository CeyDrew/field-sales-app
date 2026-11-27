import 'package:field_sales/features/home/presentation/home_shell.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

abstract final class Routes {
  static const today = '/today';
  static const customers = '/customers';
  static const catalog = '/catalog';
  static const orders = '/orders';
  static const sync = '/sync';
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: Routes.today,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(navigationShell: shell),
        branches: [
          _placeholderBranch(Routes.today, (l10n) => l10n.navToday),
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
