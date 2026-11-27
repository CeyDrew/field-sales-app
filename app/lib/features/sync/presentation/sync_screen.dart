import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/orders/data/orders_providers.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class SyncScreen extends ConsumerWidget {
  const SyncScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(syncControllerProvider);
    final last = ref.watch(lastSyncAtProvider).value;
    final entries = ref.watch(outboxEntriesProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navSync)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: Icon(
                status.lastError == null
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_off,
              ),
              title: Text(
                last == null
                    ? l10n.syncNever
                    : l10n.syncLastAt(
                        DateFormat.yMMMd(l10n.localeName).add_Hm().format(last),
                      ),
              ),
              subtitle: switch (status.lastError) {
                null => null,
                NetworkFailure() => Text(l10n.syncOfflineHint),
                final failure => Text(failure.message),
              },
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('sync.now'),
            onPressed: status.running
                ? null
                : () => ref
                      .read(syncControllerProvider.notifier)
                      .syncNow(retryFailed: true),
            icon: const Icon(Icons.sync),
            label: Text(status.running ? l10n.syncRunning : l10n.syncNow),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.outboxTitle(entries.length),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(l10n.outboxEmpty),
            ),
          for (final e in entries)
            ListTile(
              key: ValueKey('outbox.${e.id}'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(switch (OutboxStatus.values.asNameMap()[e.status]) {
                OutboxStatus.failed => Icons.schedule_send,
                OutboxStatus.conflict => Icons.warning_amber,
                OutboxStatus.rejected => Icons.block,
                _ => Icons.outbox_outlined,
              }),
              title: Text(_typeLabel(l10n, e.type)),
              subtitle: Text(
                [
                  DateFormat.Hm(l10n.localeName).format(e.createdAt.toLocal()),
                  if (e.attempts > 0) l10n.outboxAttempts(e.attempts),
                  ?e.lastError,
                ].join(' · '),
              ),
            ),
        ],
      ),
    );
  }
}

String _typeLabel(AppLocalizations l10n, String type) => switch (type) {
  'order.create' => l10n.opOrder,
  'visit.checkIn' => l10n.opCheckIn,
  'visit.checkOut' => l10n.opCheckOut,
  'delivery.complete' => l10n.opDeliveryComplete,
  'delivery.fail' => l10n.opDeliveryFail,
  'location.batch' => l10n.opLocation,
  _ => type,
};
