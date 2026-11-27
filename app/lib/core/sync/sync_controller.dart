import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/location/location_pings.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/network/network_providers.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:field_sales/core/outbox/outbox_processor.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_api.dart';
import 'package:field_sales/core/sync/sync_engine.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/features/deliveries/data/deliveries_repository.dart';
import 'package:field_sales/features/deliveries/data/proof_uploader.dart';
import 'package:field_sales/features/orders/data/orders_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'sync_controller.g.dart';

final class SyncStatus {
  const SyncStatus({this.running = false, this.lastError});

  final bool running;
  final ApiFailure? lastError;

  bool get offline => lastError is NetworkFailure;
}

@Riverpod(keepAlive: true)
SyncApi syncApi(Ref ref) => SyncApi(ref.watch(apiClientProvider));

@Riverpod(keepAlive: true)
OutboxPusher outboxPusher(Ref ref) {
  final db = ref.watch(appDatabaseProvider);
  final clock = ref.watch(clockProvider);
  final pings = LocationPingStore(db);
  final processor = OutboxProcessor(
    db: db,
    api: ref.watch(syncApiProvider),
    clock: clock,
    handlers: {OrdersRepository.createType: OrderResultHandler(db)},
    directSenders: {
      DeliveriesRepository.proofType: ProofUploader(
        ref.watch(apiClientProvider),
      ).call,
    },
  );
  return () async {
    await pings.flushToOutbox(clock());
    await processor();
    await pings.prune(clock());
  };
}

@Riverpod(keepAlive: true)
SyncEngine syncEngine(Ref ref) => SyncEngine(
  db: ref.watch(appDatabaseProvider),
  api: ref.watch(syncApiProvider),
  pusher: ref.watch(outboxPusherProvider),
  clock: ref.watch(clockProvider),
);

@Riverpod(keepAlive: true)
class SyncController extends _$SyncController {
  @override
  SyncStatus build() => const SyncStatus();

  /// Never throws: the outcome is reflected in [state] and the sync badge.
  /// [retryFailed] skips the backoff wait, for reconnects and manual syncs.
  Future<void> syncNow({bool retryFailed = false}) async {
    final user = ref.read(sessionControllerProvider).value?.user;
    if (user == null) return;
    if (retryFailed) await Outbox(ref.read(appDatabaseProvider)).retryNow();
    state = SyncStatus(running: true, lastError: state.lastError);
    try {
      await ref.read(syncEngineProvider).sync(userId: user.id);
      state = const SyncStatus();
    } on Object catch (e) {
      state = SyncStatus(lastError: ApiFailure.from(e));
    }
  }
}

@riverpod
Stream<DateTime?> lastSyncAt(Ref ref) => ref
    .watch(appDatabaseProvider)
    .watchMeta(PullApplier.lastPullKey)
    .map((v) => v == null ? null : DateTime.parse(v).toLocal());

@Riverpod(keepAlive: true)
Stream<bool> online(Ref ref) => Connectivity().onConnectivityChanged.map(
  (results) => results.any((r) => r != ConnectivityResult.none),
);

/// Alive while the signed-in shell is on screen: syncs once on entry and
/// again whenever connectivity comes back.
@riverpod
void syncTriggers(Ref ref) {
  final controller = ref.read(syncControllerProvider.notifier);
  unawaited(Future.microtask(controller.syncNow));
  ref.listen(onlineProvider, (previous, next) {
    if (next.value == true && previous?.value == false) {
      unawaited(controller.syncNow(retryFailed: true));
    }
  });
}
