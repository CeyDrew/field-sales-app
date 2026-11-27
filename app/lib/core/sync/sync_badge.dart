import 'package:field_sales/core/router/app_router.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// App bar indicator. Network state changes only this badge, never the
/// screen content, which always comes from the local database.
class SyncBadge extends ConsumerWidget {
  const SyncBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(syncControllerProvider);
    final last = ref.watch(lastSyncAtProvider).value;
    final when = last == null
        ? l10n.syncNever
        : DateFormat.Hm(l10n.localeName).format(last);

    final (icon, label) = switch (status) {
      SyncStatus(running: true) => (null, l10n.syncRunning),
      SyncStatus(offline: true) => (Icons.cloud_off, l10n.syncOffline(when)),
      SyncStatus(lastError: _?) => (Icons.sync_problem, l10n.syncFailed(when)),
      _ => (Icons.cloud_done_outlined, l10n.syncDone(when)),
    };

    return IconButton(
      key: const Key('sync.badge'),
      tooltip: label,
      onPressed: () => context.go(Routes.sync),
      icon: icon == null
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon, semanticLabel: label),
    );
  }
}
