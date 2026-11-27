import 'package:drift/drift.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/network/network_providers.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:latlong2/latlong.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

part 'visits_repository.g.dart';

typedef PlannedVisit = ({Visit visit, Customer? customer});

/// Visit notes and check-in/out are append-only and written only by their
/// owner, so they never conflict: they are queued and replayed in order.
class VisitsRepository {
  VisitsRepository(this._db, {DateTime Function()? clock, Uuid? uuid})
    : _outbox = Outbox(_db),
      _clock = clock ?? DateTime.now,
      _uuid = uuid ?? const Uuid();

  static const checkInType = 'visit.checkIn';
  static const checkOutType = 'visit.checkOut';

  final AppDatabase _db;
  final Outbox _outbox;
  final DateTime Function() _clock;
  final Uuid _uuid;

  Stream<List<PlannedVisit>> watchToday() {
    final now = _clock();
    final today =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final query =
        _db.select(_db.visits).join([
            leftOuterJoin(
              _db.customers,
              _db.customers.id.equalsExp(_db.visits.customerId),
            ),
          ])
          ..where(_db.visits.plannedDate.equals(today))
          ..orderBy([OrderingTerm.asc(_db.visits.sequence)]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          (
            visit: row.readTable(_db.visits),
            customer: row.readTableOrNull(_db.customers),
          ),
      ],
    );
  }

  Future<void> checkIn(int visitId, {LatLng? position}) {
    final now = _clock();
    return _db.transaction(() async {
      await _update(
        visitId,
        VisitsCompanion(
          status: const Value('CheckedIn'),
          checkInAt: Value(now.toUtc()),
        ),
      );
      await _outbox.enqueue(
        id: _uuid.v4(),
        type: checkInType,
        now: now,
        entityKey: 'visit:$visitId',
        payload: {
          'visitId': visitId,
          'at': now.toUtc().toIso8601String(),
          'latitude': position?.latitude,
          'longitude': position?.longitude,
        },
      );
    });
  }

  Future<void> checkOut(int visitId, {String? note}) {
    final now = _clock();
    return _db.transaction(() async {
      await _update(
        visitId,
        VisitsCompanion(
          status: const Value('Completed'),
          checkOutAt: Value(now.toUtc()),
          note: Value(note),
        ),
      );
      await _outbox.enqueue(
        id: _uuid.v4(),
        type: checkOutType,
        now: now,
        entityKey: 'visit:$visitId',
        payload: {
          'visitId': visitId,
          'at': now.toUtc().toIso8601String(),
          'note': note,
        },
      );
    });
  }

  Future<void> _update(int id, VisitsCompanion change) =>
      (_db.update(_db.visits)..where((v) => v.id.equals(id))).write(change);
}

@Riverpod(keepAlive: true)
VisitsRepository visitsRepository(Ref ref) => VisitsRepository(
  ref.watch(appDatabaseProvider),
  clock: ref.watch(clockProvider),
);

@riverpod
Stream<List<PlannedVisit>> todayVisits(Ref ref) =>
    ref.watch(visitsRepositoryProvider).watchToday();
