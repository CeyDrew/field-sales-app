import 'package:field_sales/core/router/app_router.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Bottom navigation shell; each tab keeps its own navigation stack.
/// Sales reps and drivers see different tabs over the same branches.
class HomeShell extends ConsumerWidget {
  const HomeShell({required this.navigationShell, super.key});

  static const List<AppTab> salesTabs = [
    AppTab.today,
    AppTab.customers,
    AppTab.catalog,
    AppTab.orders,
    AppTab.map,
    AppTab.sync,
  ];
  static const List<AppTab> driverTabs = [
    AppTab.today,
    AppTab.deliveries,
    AppTab.sync,
  ];

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(syncTriggersProvider);
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(sessionControllerProvider).value?.user;
    final tabs = (user?.isDriver ?? false) ? driverTabs : salesTabs;
    final current = tabs.indexOf(AppTab.values[navigationShell.currentIndex]);

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: current < 0 ? 0 : current,
        onDestinationSelected: (index) {
          final branch = tabs[index].index;
          navigationShell.goBranch(
            branch,
            initialLocation: branch == navigationShell.currentIndex,
          );
        },
        destinations: [
          for (final tab in tabs)
            switch (tab) {
              AppTab.today => NavigationDestination(
                icon: const Icon(Icons.today_outlined),
                label: l10n.navToday,
              ),
              AppTab.customers => NavigationDestination(
                icon: const Icon(Icons.store_outlined),
                label: l10n.navCustomers,
              ),
              AppTab.catalog => NavigationDestination(
                icon: const Icon(Icons.inventory_2_outlined),
                label: l10n.navCatalog,
              ),
              AppTab.orders => NavigationDestination(
                icon: const Icon(Icons.receipt_long_outlined),
                label: l10n.navOrders,
              ),
              AppTab.deliveries => NavigationDestination(
                icon: const Icon(Icons.local_shipping_outlined),
                label: l10n.navDeliveries,
              ),
              AppTab.map => NavigationDestination(
                icon: const Icon(Icons.map_outlined),
                label: l10n.navMap,
              ),
              AppTab.sync => NavigationDestination(
                icon: const Icon(Icons.sync),
                label: l10n.navSync,
              ),
            },
        ],
      ),
    );
  }
}
