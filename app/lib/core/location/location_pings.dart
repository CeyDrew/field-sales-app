import 'package:drift/drift.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';

typedef Fix = ({LatLng position, DateTime at, double accuracy});

/// Keep a fix if a minute has passed or the device moved 50 m. The OS
/// already filters by distance; this also caps bursts and drops fixes too
/// inaccurate to be useful.
bool shouldRecord(Fix? last, Fix next) {
  const minInterval = Duration(minutes: 1);
  const minDistance = 50.0;
  const maxAccuracy = 100.0;
  if (next.accuracy > maxAccuracy) return false;
  if (last == null) return true;
  return next.at.difference(last.at) >= minInterval ||
      const Distance()(last.position, next.position) >= minDistance;
}

/// Pings collect locally and leave as one `location.batch` outbox entry per
/// sync, so an hour offline costs one request, not sixty.
class LocationPingStore {
  LocationPingStore(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  static const batchType = 'location.batch';
  static const maxBatch = 500;

  final AppDatabase _db;
  final Uuid _uuid;

  Future<void> record(Fix fix) => _db
      .into(_db.locationPings)
      .insert(
        LocationPingsCompanion.insert(
          id: _uuid.v4(),
          recordedAt: fix.at.toUtc(),
          latitude: fix.position.latitude,
          longitude: fix.position.longitude,
          accuracy: fix.accuracy,
        ),
      );

  /// Moves unsent pings into outbox entries. Pings are marked sent in the
  /// same transaction, so each ends up in exactly one batch.
  Future<void> flushToOutbox(DateTime now) => _db.transaction(() async {
    while (true) {
      final pings =
          await (_db.select(_db.locationPings)
                ..where((p) => p.sent.equals(false))
                ..orderBy([(p) => OrderingTerm.asc(p.recordedAt)])
                ..limit(maxBatch))
              .get();
      if (pings.isEmpty) return;
      await Outbox(_db).enqueue(
        id: _uuid.v4(),
        type: batchType,
        now: now,
        payload: {
          'points': [
            for (final p in pings)
              {
                'id': p.id,
                'at': p.recordedAt.toIso8601String(),
                'latitude': p.latitude,
                'longitude': p.longitude,
                'accuracy': p.accuracy,
              },
          ],
        },
      );
      await (_db.update(_db.locationPings)
            ..where((p) => p.id.isIn(pings.map((x) => x.id))))
          .write(const LocationPingsCompanion(sent: Value(true)));
    }
  });

  /// Sent pings are only kept for a day for the map trail.
  Future<void> prune(DateTime now) =>
      (_db.delete(_db.locationPings)..where(
            (p) =>
                p.sent.equals(true) &
                p.recordedAt.isSmallerThanValue(
                  now.toUtc().subtract(const Duration(days: 1)),
                ),
          ))
          .go();
}
