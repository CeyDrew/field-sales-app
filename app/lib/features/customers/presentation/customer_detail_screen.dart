import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/sync/sync_badge.dart';
import 'package:field_sales/core/util/money.dart';
import 'package:field_sales/features/customers/data/customers_repository.dart';
import 'package:field_sales/features/orders/presentation/order_status_chip.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({required this.customerId, super.key});

  final int customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final customer = ref.watch(customerProvider(customerId)).value;
    final orders = ref.watch(customerOrdersProvider(customerId)).value ?? [];

    if (customer == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l10n.noResults)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(customer.name),
        actions: const [SyncBadge()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('customer.newOrder'),
        onPressed: () => context.go('/customers/$customerId/order'),
        icon: const Icon(Icons.add_shopping_cart),
        label: Text(l10n.newOrder),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          _InfoCard(customer: customer),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              l10n.recentOrders,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (orders.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l10n.noOrdersYet),
            ),
          for (final order in orders)
            ListTile(
              title: Text(order.orderNumber ?? l10n.orderNotSentYet),
              subtitle: Text(
                DateFormat.yMMMd(l10n.localeName).format(order.orderDate),
              ),
              leading: OrderStatusChip(order: order),
              trailing: Text(
                formatMoney(order.totalCents, locale: l10n.localeName),
              ),
              onTap: () => context.go('/orders/${order.localId}'),
            ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.customer});

  final Customer customer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final available = customer.creditLimitCents - customer.balanceCents;
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(customer.code, style: theme.textTheme.labelMedium),
            if (customer.address case final address?)
              _Line(
                icon: Icons.place_outlined,
                text: '$address, ${customer.city}',
              )
            else
              _Line(icon: Icons.place_outlined, text: customer.city),
            if (customer.phone case final phone?)
              _Line(icon: Icons.phone_outlined, text: phone),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: _Figure(
                    label: l10n.balance,
                    value: formatMoney(
                      customer.balanceCents,
                      locale: l10n.localeName,
                    ),
                  ),
                ),
                Expanded(
                  child: _Figure(
                    label: l10n.availableCredit,
                    value: formatMoney(available, locale: l10n.localeName),
                    color: available < 0 ? theme.colorScheme.error : null,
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

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelMedium),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(color: color),
        ),
      ],
    );
  }
}
