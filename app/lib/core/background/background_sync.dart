// The vm:entry-point pragma makes the linter treat this as an executable
// library; its other members are used from bootstrap.dart.
// ignore_for_file: unreachable_from_main

import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/network/network_providers.dart';
import 'package:field_sales/core/notifications/sync_notifications.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';

const backgroundSyncTask = 'field-sales.sync';

/// Every 15 minutes (Android's minimum) when there is a network. The OS may
/// delay it under Doze or battery saver; it is a safety net, not a timer.
Future<void> registerBackgroundSync() async {
  await Workmanager().initialize(callbackDispatcher);
  await Workmanager().registerPeriodicTask(
    backgroundSyncTask,
    backgroundSyncTask,
    frequency: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}

/// Runs in a separate isolate with no UI: builds its own provider
/// container, syncs with the stored session and notifies about orders the
/// server answered while the app was closed.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(AppConfig.fromEnvironment()),
      ],
    );
    try {
      return await runBackgroundSync(container, SyncNotifications());
    } on Object {
      // Let WorkManager retry later with its own backoff.
      return false;
    } finally {
      container.dispose();
    }
  });
}

/// Returns true when there was nothing to do or the sync succeeded.
Future<bool> runBackgroundSync(
  ProviderContainer container,
  SyncNotifications notifications,
) async {
  final user = await container.read(sessionStoreProvider).user();
  final tokens = await container.read(sessionStoreProvider).tokens();
  if (user == null || tokens == null) return true;

  final db = container.read(appDatabaseProvider);
  final before = await pendingOrderIds(db);
  await container.read(syncEngineProvider).sync(userId: user.id);
  final summary = await summarise(db, before);
  if (!summary.isEmpty) {
    await notifications.init();
    await notifications.show(summary);
  }
  return true;
}
