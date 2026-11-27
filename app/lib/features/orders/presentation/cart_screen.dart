import 'dart:async';

import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/core/util/money.dart';
import 'package:field_sales/features/catalog/data/catalog_repository.dart';
import 'package:field_sales/features/customers/data/customers_repository.dart';
import 'package:field_sales/features/orders/data/orders_providers.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final StreamProvider<List<Warehouse>> _warehousesProvider =
    StreamProvider.autoDispose<List<Warehouse>>(
      (ref) {
        final db = ref.watch(appDatabaseProvider);
        return db.select(db.warehouses).watch();
      },
    );

/// Product picker with quantity steppers. Works fully offline: the order
/// is saved locally and queued; the server decides prices and stock later.
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({required this.customerId, super.key});

  final int customerId;

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  String _query = '';
  bool _saving = false;

  Future<void> _place(int defaultWarehouseId) async {
    setState(() => _saving = true);
    final localId = await ref
        .read(cartControllerProvider(widget.customerId).notifier)
        .place(defaultWarehouseId: defaultWarehouseId);
    unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.orderSavedOffline)));
    context.go('/orders/$localId');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cart = ref.watch(cartControllerProvider(widget.customerId));
    final controller = ref.read(
      cartControllerProvider(widget.customerId).notifier,
    );
    final customer = ref.watch(customerProvider(widget.customerId)).value;
    final warehouses = ref.watch(_warehousesProvider).value ?? const [];
    final products = ref.watch(productsProvider(_query)).value ?? const [];

    final defaultWarehouse = warehouses
        .where((w) => w.city == customer?.city)
        .followedBy(warehouses)
        .firstOrNull;
    final warehouseId = cart.warehouseId ?? defaultWarehouse?.id;

    return Scaffold(
      appBar: AppBar(
        title: Text(customer?.name ?? l10n.newOrder),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(124),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              children: [
                DropdownButtonFormField<int>(
                  key: const Key('cart.warehouse'),
                  initialValue: warehouseId,
                  decoration: InputDecoration(
                    labelText: l10n.warehouse,
                    isDense: true,
                  ),
                  items: [
                    for (final w in warehouses)
                      DropdownMenuItem(value: w.id, child: Text(w.name)),
                  ],
                  onChanged: (id) {
                    if (id != null) controller.setWarehouse(id);
                  },
                ),
                const SizedBox(height: 8),
                SearchBar(
                  key: const Key('cart.search'),
                  hintText: l10n.catalogSearch,
                  leading: const Icon(Icons.search),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ],
            ),
          ),
        ),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: products.length,
        itemBuilder: (context, index) {
          final (:product, stock: _) = products[index];
          return _CartRow(
            product: product,
            warehouseId: warehouseId,
            quantity: cart.quantityOf(product.id),
            onChanged: (q) => controller.setQuantity(product, q),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            key: const Key('cart.place'),
            onPressed: cart.lines.isEmpty || warehouseId == null || _saving
                ? null
                : () => _place(warehouseId),
            child: Text(
              l10n.placeOrder(
                cart.lines.length,
                formatMoney(cart.totalCents, locale: l10n.localeName),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CartRow extends ConsumerWidget {
  const _CartRow({
    required this.product,
    required this.warehouseId,
    required this.quantity,
    required this.onChanged,
  });

  final Product product;
  final int? warehouseId;
  final int quantity;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final stock =
        ref
            .watch(productStockProvider(product.id))
            .value
            ?.where((s) => s.warehouse.id == warehouseId)
            .firstOrNull
            ?.quantity ??
        0;
    final short = quantity > stock;
    final scheme = Theme.of(context).colorScheme;

    return ListTile(
      key: ValueKey('cart.product.${product.id}'),
      title: Text(product.name),
      subtitle: Text(
        '${formatMoney(product.unitPriceCents, locale: l10n.localeName)} · '
        '${l10n.stockCount(stock, product.unit)}'
        '${short ? ' · ${l10n.stockShortWarning}' : ''}',
        style: short ? TextStyle(color: scheme.error) : null,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: l10n.decrease,
            onPressed: quantity == 0 ? null : () => onChanged(quantity - 1),
            icon: const Icon(Icons.remove_circle_outline),
          ),
          SizedBox(
            width: 32,
            child: Text(
              '$quantity',
              key: ValueKey('cart.qty.${product.id}'),
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            key: ValueKey('cart.add.${product.id}'),
            tooltip: l10n.increase,
            onPressed: () => onChanged(quantity + 1),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}
