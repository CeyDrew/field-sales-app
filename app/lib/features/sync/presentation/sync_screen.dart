import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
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
                : () => ref.read(syncControllerProvider.notifier).syncNow(),
            icon: const Icon(Icons.sync),
            label: Text(status.running ? l10n.syncRunning : l10n.syncNow),
          ),
        ],
      ),
    );
  }
}
