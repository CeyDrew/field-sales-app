import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_api.dart';

/// Sends the outbox. Implemented by the outbox processor.
typedef OutboxPusher = Future<void> Function();

/// One sync round: push local writes first, then pull the delta.
///
/// Push first so the pull already contains the server's answer to what we
/// just sent (confirmed order numbers, new stock levels).
final class SyncEngine {
  SyncEngine({
    required AppDatabase db,
    required SyncApi api,
    required OutboxPusher pusher,
    DateTime Function()? clock,
  }) : _db = db,
       _api = api,
       _pusher = pusher,
       _clock = clock ?? DateTime.now,
       _applier = PullApplier(db);

  static const ownerKey = 'sync.owner';
  static const maxPages = 50;

  final AppDatabase _db;
  final SyncApi _api;
  final OutboxPusher _pusher;
  final DateTime Function() _clock;
  final PullApplier _applier;
  Future<void>? _running;

  /// Concurrent triggers (connectivity, pull-to-refresh, timer) join the
  /// round already in progress instead of starting a second one.
  Future<void> sync({required String userId}) =>
      _running ??= _run(userId).whenComplete(() => _running = null);

  Future<void> _run(String userId) async {
    await _ensureOwner(userId);
    await _pusher();
    await pull();
  }

  Future<void> pull() async {
    for (var page = 0; page < maxPages; page++) {
      final cursor = await _db.meta(PullApplier.cursorKey);
      final changes = await _api.changes(cursor);
      await _applier.apply(changes, now: _clock());
      if (changes['hasMore'] != true) return;
    }
    throw const ServerFailure('sync did not converge');
  }

  /// Local data belongs to one user. A different sign-in starts from empty.
  Future<void> _ensureOwner(String userId) async {
    final owner = await _db.meta(ownerKey);
    if (owner == userId) return;
    if (owner != null) await _db.clearAll();
    await _db.setMeta(ownerKey, userId);
  }
}
