import 'package:field_sales/core/sync/sync_badge.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/core/util/money.dart';
import 'package:field_sales/features/customers/data/customers_repository.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final customers = ref.watch(customersProvider(_query));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navCustomers),
        actions: const [SyncBadge()],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SearchBar(
              key: const Key('customers.search'),
              hintText: l10n.customersSearch,
              leading: const Icon(Icons.search),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref
            .read(syncControllerProvider.notifier)
            .syncNow(retryFailed: true),
        child: switch (customers) {
          AsyncData(:final value) when value.isEmpty => _EmptyList(
            text: _query.isEmpty ? l10n.emptyBeforeSync : l10n.noResults,
          ),
          AsyncData(:final value) => ListView.builder(
            itemCount: value.length,
            itemBuilder: (context, index) {
              final c = value[index];
              return ListTile(
                key: ValueKey('customer.${c.id}'),
                title: Text(c.name),
                subtitle: Text('${c.code} · ${c.city}'),
                trailing: Text(
                  formatMoney(c.balanceCents, locale: l10n.localeName),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                onTap: () => context.go('/customers/${c.id}'),
              );
            },
          ),
          AsyncError(:final error) => _EmptyList(text: '$error'),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

/// Scrollable so pull-to-refresh works on an empty list too.
class _EmptyList extends StatelessWidget {
  const _EmptyList({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, textAlign: TextAlign.center),
      ),
    ],
  );
}
