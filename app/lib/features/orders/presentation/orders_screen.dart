import 'package:field_sales/core/sync/sync_badge.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/core/util/money.dart';
import 'package:field_sales/features/orders/data/orders_providers.dart';
import 'package:field_sales/features/orders/data/orders_repository.dart';
import 'package:field_sales/features/orders/presentation/order_status_chip.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  OrderFilter _filter = OrderFilter.all;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final orders = ref.watch(ordersProvider(_filter)).value ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navOrders),
        actions: const [SyncBadge()],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SegmentedButton<OrderFilter>(
              segments: [
                ButtonSegment(
                  value: OrderFilter.all,
                  label: Text(l10n.filterAll),
                ),
                ButtonSegment(
                  value: OrderFilter.open,
                  label: Text(l10n.filterPending),
                ),
                ButtonSegment(
                  value: OrderFilter.problems,
                  label: Text(l10n.filterProblems),
                ),
              ],
              selected: {_filter},
              onSelectionChanged: (s) => setState(() => _filter = s.single),
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref
            .read(syncControllerProvider.notifier)
            .syncNow(retryFailed: true),
        child: orders.isEmpty
            ? ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(l10n.noResults, textAlign: TextAlign.center),
                  ),
                ],
              )
            : ListView.builder(
                itemCount: orders.length,
                itemBuilder: (context, index) {
                  final order = orders[index];
                  return ListTile(
                    key: ValueKey('order.${order.localId}'),
                    title: Text(order.orderNumber ?? l10n.orderNotSentYet),
                    subtitle: Text(
                      DateFormat.yMMMd(
                        l10n.localeName,
                      ).add_Hm().format(order.orderDate.toLocal()),
                    ),
                    leading: OrderStatusChip(order: order),
                    trailing: Text(
                      formatMoney(order.totalCents, locale: l10n.localeName),
                    ),
                    onTap: () => context.go('/orders/${order.localId}'),
                  );
                },
              ),
      ),
    );
  }
}
