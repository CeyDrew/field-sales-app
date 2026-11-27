import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/router/app_router.dart';
import 'package:field_sales/core/sync/sync_badge.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/core/util/money.dart';
import 'package:field_sales/features/catalog/data/catalog_repository.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final products = ref.watch(productsProvider(_query));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navCatalog),
        actions: const [SyncBadge()],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SearchBar(
              key: const Key('catalog.search'),
              controller: _search,
              hintText: l10n.catalogSearch,
              leading: const Icon(Icons.search),
              onChanged: (value) => setState(() => _query = value),
              trailing: [
                IconButton(
                  key: const Key('catalog.scan'),
                  tooltip: l10n.scanBarcode,
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed: () async {
                    final code = await context.push<String>(Routes.scan);
                    if (code == null) return;
                    _search.text = code;
                    setState(() => _query = code);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref
            .read(syncControllerProvider.notifier)
            .syncNow(retryFailed: true),
        child: switch (products) {
          AsyncData(:final value) when value.isEmpty => ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  _query.isEmpty ? l10n.emptyBeforeSync : l10n.noResults,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          AsyncData(:final value) => ListView.builder(
            itemCount: value.length,
            itemBuilder: (context, index) {
              final (:product, :stock) = value[index];
              return ProductTile(
                product: product,
                stock: stock,
                onTap: () => showStockSheet(context, product),
              );
            },
          ),
          AsyncError(:final error) => Center(child: Text('$error')),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class ProductTile extends StatelessWidget {
  const ProductTile({
    required this.product,
    required this.stock,
    this.onTap,
    this.trailing,
    super.key,
  });

  final Product product;
  final int stock;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey('product.${product.id}'),
      title: Text(product.name),
      subtitle: Text(
        '${product.sku} · ${formatMoney(product.unitPriceCents, locale: l10n.localeName)}',
      ),
      trailing:
          trailing ??
          Text(
            l10n.stockCount(stock, product.unit),
            style: TextStyle(color: stock > 0 ? null : scheme.error),
          ),
      onTap: onTap,
    );
  }
}

Future<void> showStockSheet(BuildContext context, Product product) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => _StockSheet(product: product),
    );

class _StockSheet extends ConsumerWidget {
  const _StockSheet({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final rows = ref.watch(productStockProvider(product.id)).value ?? [];
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(
              product.name,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text(
              [product.sku, ?product.barcode, product.category].join(' · '),
            ),
          ),
          const Divider(),
          for (final (:warehouse, :quantity) in rows)
            ListTile(
              dense: true,
              title: Text(warehouse.name),
              trailing: Text(l10n.stockCount(quantity, product.unit)),
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
