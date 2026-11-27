import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:field_sales/core/database/database_provider.dart';

enum OutboxStatus {
  /// Waiting for the next sync round.
  pending,

  /// In the request that is on the wire right now.
  sending,

  /// Transient failure (network, 5xx); retried after its next attempt time.
  failed,

  /// Server needs a user decision (e.g. price changed).
  conflict,

  /// Server refused it for good; shown with the reason.
  rejected,
}

/// Exponential backoff with ±20% jitter, capped: 5 s, 10 s, 20 s ... 15 min.
/// Jitter spreads reconnect storms when many devices come back at once.
Duration backoff(int attempts, {Random? random}) {
  const base = Duration(seconds: 5);
  const cap = Duration(minutes: 15);
  final exponent = min(attempts - 1, 20).clamp(0, 20);
  final raw = min(base.inMilliseconds * pow(2, exponent), cap.inMilliseconds);
  final jitter = 0.8 + (random ?? Random()).nextDouble() * 0.4;
  return Duration(milliseconds: (raw * jitter).round());
}

/// Typed access to the outbox table.
class Outbox {
  Outbox(this._db);

  final AppDatabase _db;

  $OutboxEntriesTable get _t => _db.outboxEntries;

  /// Call inside the transaction that makes the local change.
  Future<void> enqueue({
    required String id,
    required String type,
    required Map<String, dynamic> payload,
    required DateTime now,
    String? entityKey,
  }) => _db
      .into(_t)
      .insert(
        OutboxEntriesCompanion.insert(
          id: id,
          type: type,
          payload: jsonEncode(payload),
          createdAt: now,
          status: OutboxStatus.pending.name,
          entityKey: Value(entityKey),
        ),
      );

  /// Entries that may be sent now, oldest first.
  Future<List<OutboxEntry>> due(DateTime now, {required int limit}) =>
      (_db.select(_t)
            ..where(
              (e) =>
                  e.status.equals(OutboxStatus.pending.name) |
                  (e.status.equals(OutboxStatus.failed.name) &
                      (e.nextAttemptAt.isNull() |
                          e.nextAttemptAt.isSmallerOrEqualValue(now))),
            )
            ..orderBy([(e) => OrderingTerm.asc(e.createdAt)])
            ..limit(limit))
          .get();

  /// A crash while sending leaves rows in `sending`; they go back to the
  /// queue. Resending is safe because the id is the idempotency key.
  Future<void> recoverInterrupted() =>
      (_db.update(
        _t,
      )..where((e) => e.status.equals(OutboxStatus.sending.name))).write(
        OutboxEntriesCompanion(status: Value(OutboxStatus.pending.name)),
      );

  /// Backoff is for a flaky connection. When the connection comes back or
  /// the user asks, waiting entries are due again right away.
  Future<void> retryNow() =>
      (_db.update(_t)..where((e) => e.status.equals(OutboxStatus.failed.name)))
          .write(const OutboxEntriesCompanion(nextAttemptAt: Value(null)));

  Future<void> markSending(Iterable<String> ids) =>
      (_db.update(_t)..where((e) => e.id.isIn(ids))).write(
        OutboxEntriesCompanion(status: Value(OutboxStatus.sending.name)),
      );

  Future<void> remove(String id) =>
      (_db.delete(_t)..where((e) => e.id.equals(id))).go();

  Future<void> markFailed(
    OutboxEntry entry, {
    required DateTime now,
    required String error,
    Random? random,
  }) {
    final attempts = entry.attempts + 1;
    return (_db.update(_t)..where((e) => e.id.equals(entry.id))).write(
      OutboxEntriesCompanion(
        status: Value(OutboxStatus.failed.name),
        attempts: Value(attempts),
        lastError: Value(error),
        nextAttemptAt: Value(now.add(backoff(attempts, random: random))),
      ),
    );
  }

  Future<void> markFinal(
    String id,
    OutboxStatus status, {
    String? error,
    Map<String, dynamic>? conflict,
  }) => (_db.update(_t)..where((e) => e.id.equals(id))).write(
    OutboxEntriesCompanion(
      status: Value(status.name),
      lastError: Value(error),
      conflictJson: Value(conflict == null ? null : jsonEncode(conflict)),
    ),
  );

  /// Puts a conflicted or failed entry back in the queue, optionally with a
  /// corrected payload. The id (idempotency key) stays the same.
  Future<void> requeue(String id, {Map<String, dynamic>? payload}) =>
      (_db.update(_t)..where((e) => e.id.equals(id))).write(
        OutboxEntriesCompanion(
          status: Value(OutboxStatus.pending.name),
          nextAttemptAt: const Value(null),
          lastError: const Value(null),
          conflictJson: const Value(null),
          payload: payload == null
              ? const Value.absent()
              : Value(jsonEncode(payload)),
        ),
      );

  Stream<List<OutboxEntry>> watchAll() => (_db.select(
    _t,
  )..orderBy([(e) => OrderingTerm.asc(e.createdAt)])).watch();

  Stream<int> watchUnsentCount() {
    final count = _t.id.count();
    return (_db.selectOnly(_t)
          ..addColumns([count])
          ..where(_t.status.isNotIn([OutboxStatus.rejected.name])))
        .watchSingle()
        .map((row) => row.read(count) ?? 0);
  }
}
