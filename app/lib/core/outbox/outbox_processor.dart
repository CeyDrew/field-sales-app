import 'dart:convert';
import 'dart:math';

import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:field_sales/core/sync/sync_api.dart';

/// What a feature does locally when the server answers one of its entries.
/// Each callback runs in the transaction that also updates the outbox row.
abstract class OutboxResultHandler {
  const OutboxResultHandler();

  Future<void> onApplied(OutboxEntry entry, Map<String, dynamic>? data) async {}

  Future<void> onConflict(OutboxEntry entry, PushResult result) async {}

  Future<void> onRejected(OutboxEntry entry, String reason) async {}
}

final class _NoopHandler extends OutboxResultHandler {
  const _NoopHandler();
}

/// Sends due outbox entries in order, batch by batch, and records the
/// server's answer per entry.
///
/// - applied / duplicate: the entry is done. "duplicate" means the server
///   already had this id, e.g. our previous attempt arrived but its response
///   was lost; the stored answer comes back and is applied once.
/// - conflict: kept, waits for the user.
/// - rejected: kept with the reason, never retried automatically.
/// - transport failure: every entry in the batch backs off and stays queued.
final class OutboxProcessor {
  OutboxProcessor({
    required AppDatabase db,
    required SyncApi api,
    required Map<String, OutboxResultHandler> handlers,
    DateTime Function()? clock,
    Random? random,
  }) : _db = db,
       _outbox = Outbox(db),
       _api = api,
       _handlers = handlers,
       _clock = clock ?? DateTime.now,
       _random = random;

  final AppDatabase _db;
  final Outbox _outbox;
  final SyncApi _api;
  final Map<String, OutboxResultHandler> _handlers;
  final DateTime Function() _clock;
  final Random? _random;

  Future<void> call() async {
    await _outbox.recoverInterrupted();
    while (true) {
      final batch = await _outbox.due(_clock(), limit: SyncApi.maxPushBatch);
      if (batch.isEmpty) return;
      await _outbox.markSending(batch.map((e) => e.id));

      final List<PushResult> results;
      try {
        results = await _api.push([
          for (final e in batch)
            PushOperation(
              id: e.id,
              type: e.type,
              payload: jsonDecode(e.payload) as Map<String, dynamic>,
            ),
        ]);
      } on ApiFailure catch (failure) {
        if (failure is ValidationFailure || failure is ForbiddenFailure) {
          for (final e in batch) {
            await _reject(e, failure.message);
          }
          continue;
        }
        for (final e in batch) {
          await _outbox.markFailed(
            e,
            now: _clock(),
            error: failure.message,
            random: _random,
          );
        }
        rethrow;
      }

      final byId = {for (final r in results) r.id: r};
      for (final entry in batch) {
        await _record(entry, byId[entry.id]);
      }
      if (batch.length < SyncApi.maxPushBatch) return;
    }
  }

  Future<void> _record(OutboxEntry entry, PushResult? result) async {
    final handler = _handlers[entry.type] ?? const _NoopHandler();
    switch (result?.status) {
      case null:
        await _outbox.markFailed(
          entry,
          now: _clock(),
          error: 'no result',
          random: _random,
        );
      case PushStatus.applied || PushStatus.duplicate:
        await _db.transaction(() async {
          await handler.onApplied(entry, result!.data);
          await _outbox.remove(entry.id);
        });
      case PushStatus.conflict:
        await _db.transaction(() async {
          await handler.onConflict(entry, result!);
          await _outbox.markFinal(
            entry.id,
            OutboxStatus.conflict,
            error: result.code,
            conflict: result.data,
          );
        });
      case PushStatus.rejected:
        await _reject(entry, result!.message ?? result.code ?? 'rejected');
    }
  }

  Future<void> _reject(OutboxEntry entry, String reason) =>
      _db.transaction(() async {
        await (_handlers[entry.type] ?? const _NoopHandler()).onRejected(
          entry,
          reason,
        );
        await _outbox.markFinal(entry.id, OutboxStatus.rejected, error: reason);
      });
}
