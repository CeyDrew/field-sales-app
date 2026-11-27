import 'dart:async';

import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/core/util/money.dart';
import 'package:field_sales/features/customers/data/customers_repository.dart';
import 'package:field_sales/features/orders/data/orders_providers.dart';
import 'package:field_sales/features/orders/domain/order_sync_state.dart';
import 'package:field_sales/features/orders/presentation/order_status_chip.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({required this.localId, super.key});

  final int localId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(orderDetailProvider(localId)).value;
    if (detail == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l10n.noResults)),
      );
    }
    final (:order, :lines) = detail;
    final customer = ref.watch(customerProvider(order.customerId)).value;
    final state = OrderSyncState.values.asNameMap()[order.syncState];
    String money(int cents) => formatMoney(cents, locale: l10n.localeName);

    return Scaffold(
      appBar: AppBar(title: Text(order.orderNumber ?? l10n.orderNotSentYet)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ListTile(
            title: Text(customer?.name ?? '#${order.customerId}'),
            subtitle: order.note == null ? null : Text(order.note!),
            trailing: OrderStatusChip(order: order),
          ),
          if (state == OrderSyncState.pending)
            _Notice(icon: Icons.schedule, text: l10n.orderPendingHint),
          if (state == OrderSyncState.rejected)
            _Notice(
              icon: Icons.error_outline,
              text: l10n.orderRejectedHint(order.lastError ?? ''),
              error: true,
            ),
          if (state == OrderSyncState.priceChanged)
            _PriceConflict(localId: localId, lines: lines),
          const Divider(),
          for (final line in lines)
            ListTile(
              key: ValueKey('line.${line.productId}'),
              title: Text(line.productName),
              subtitle: Text(
                [
                  '${line.quantity} × ${money(line.unitPriceCents)}',
                  if (line.shortQuantity > 0)
                    l10n.lineShort(line.shortQuantity),
                ].join(' · '),
              ),
              trailing: Text(money(line.lineTotalCents)),
            ),
          const Divider(),
          ListTile(
            title: Text(l10n.total),
            trailing: Text(
              money(order.totalCents),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (state == OrderSyncState.rejected ||
              state == OrderSyncState.pending)
            Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton(
                key: const Key('order.cancel'),
                onPressed: () =>
                    ref.read(ordersRepositoryProvider).cancel(localId),
                child: Text(l10n.cancelOrder),
              ),
            ),
        ],
      ),
    );
  }
}

/// The server repriced the order. Nothing changes silently: the rep sees
/// old and new prices and either accepts the new total or cancels.
class _PriceConflict extends ConsumerWidget {
  const _PriceConflict({required this.localId, required this.lines});

  final int localId;
  final List<OrderLine> lines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    String money(int cents) => formatMoney(cents, locale: l10n.localeName);
    final changed = lines.where((l) => l.serverUnitPriceCents != null);
    final newTotal = lines.fold(
      0,
      (sum, l) =>
          sum +
          lineTotalCents(
            l.quantity,
            l.serverUnitPriceCents ?? l.unitPriceCents,
            l.discountRate,
          ),
    );

    return Card(
      key: const Key('order.conflict'),
      color: scheme.errorContainer,
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.priceChangedTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final l in changed)
              Text.rich(
                TextSpan(
                  text: '${l.productName}: ${money(l.unitPriceCents)} ',
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Icon(
                        Icons.arrow_forward,
                        size: 16,
                        semanticLabel: l10n.priceBecomes,
                      ),
                    ),
                    TextSpan(
                      text: ' ${money(l.serverUnitPriceCents!)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(l10n.newTotal(money(newTotal))),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('order.conflict.cancel'),
                    onPressed: () =>
                        ref.read(ordersRepositoryProvider).cancel(localId),
                    child: Text(l10n.cancelOrder),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('order.conflict.accept'),
                    onPressed: () async {
                      await ref
                          .read(ordersRepositoryProvider)
                          .acceptNewPrices(localId);
                      unawaited(
                        ref.read(syncControllerProvider.notifier).syncNow(),
                      );
                    },
                    child: Text(l10n.acceptNewPrices),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, this.error = false});

  final IconData icon;
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: error ? scheme.error : scheme.tertiary),
      title: Text(text),
    );
  }
}
