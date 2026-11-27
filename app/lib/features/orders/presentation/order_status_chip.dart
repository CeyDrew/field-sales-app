import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/features/orders/domain/order_sync_state.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// One status for the rep: device state while the order is on its way,
/// server lifecycle once the server has it.
class OrderStatusChip extends StatelessWidget {
  const OrderStatusChip({required this.order, super.key});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final state = OrderSyncState.values.asNameMap()[order.syncState];
    final (label, color) = switch (state) {
      OrderSyncState.pending => (l10n.orderPending, scheme.tertiary),
      OrderSyncState.priceChanged => (l10n.orderConflict, scheme.error),
      OrderSyncState.rejected => (l10n.orderRejected, scheme.error),
      OrderSyncState.cancelled => (l10n.orderCancelled, scheme.outline),
      _ => switch (order.status) {
        'Confirmed' => (l10n.orderConfirmed, scheme.primary),
        'Shipped' => (l10n.orderShipped, scheme.primary),
        'Delivered' => (l10n.orderDelivered, scheme.secondary),
        'Cancelled' => (l10n.orderCancelled, scheme.outline),
        _ => (order.status, scheme.outline),
      },
    };
    return Chip(
      label: Text(label),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: color),
      labelStyle: TextStyle(color: color),
    );
  }
}
