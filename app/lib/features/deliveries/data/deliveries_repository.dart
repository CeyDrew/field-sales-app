import 'package:drift/drift.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:field_sales/features/deliveries/domain/delivery_models.dart';
import 'package:field_sales/features/deliveries/domain/route_planner.dart';
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';

class DeliveriesRepository {
  DeliveriesRepository(this._db, {DateTime Function()? clock, Uuid? uuid})
    : _outbox = Outbox(_db),
      _clock = clock ?? DateTime.now,
      _uuid = uuid ?? const Uuid();

  static const completeType = 'delivery.complete';
  static const failType = 'delivery.fail';

  /// Sent as multipart by the proof uploader, not through `/sync/push`.
  static const proofType = 'delivery.proof';

  final AppDatabase _db;
  final Outbox _outbox;
  final DateTime Function() _clock;
  final Uuid _uuid;

  /// Today's stops in driving order: the device route if the driver
  /// optimised it, otherwise the dispatcher's sequence.
  Stream<List<Delivery>> watchToday() {
    final today = _today();
    return (_db.select(_db.deliveries)
          ..where((d) => d.plannedDate.equals(today))
          ..orderBy([
            (d) => OrderingTerm.asc(
              coalesce([d.routeOrder, d.sequence]),
            ),
          ]))
        .watch();
  }

  Stream<Delivery?> watchOne(int id) => (_db.select(
    _db.deliveries,
  )..where((d) => d.id.equals(id))).watchSingleOrNull();

  /// Marks the stop delivered and queues both the status change and the
  /// proof upload, in one transaction with the local update.
  Future<void> complete({
    required int id,
    required String recipientName,
    required String photoPath,
    required String signaturePath,
    String? note,
    LatLng? position,
  }) {
    final now = _clock();
    return _db.transaction(() async {
      await (_db.update(_db.deliveries)..where((d) => d.id.equals(id))).write(
        DeliveriesCompanion(
          status: const Value('Delivered'),
          deliveredAt: Value(now.toUtc()),
          recipientName: Value(recipientName),
          note: Value(note),
          photoPath: Value(photoPath),
          signaturePath: Value(signaturePath),
        ),
      );
      await _outbox.enqueue(
        id: _uuid.v4(),
        type: completeType,
        now: now,
        entityKey: 'delivery:$id',
        payload: {
          'deliveryId': id,
          'at': now.toUtc().toIso8601String(),
          'recipientName': recipientName,
          'note': note,
          'latitude': position?.latitude,
          'longitude': position?.longitude,
        },
      );
      await _outbox.enqueue(
        id: _uuid.v4(),
        type: proofType,
        now: now.add(const Duration(milliseconds: 1)),
        entityKey: 'delivery:$id',
        payload: {
          'deliveryId': id,
          'photoPath': photoPath,
          'signaturePath': signaturePath,
        },
      );
    });
  }

  Future<void> fail({
    required int id,
    required FailureReason reason,
    String? note,
  }) {
    final now = _clock();
    return _db.transaction(() async {
      await (_db.update(_db.deliveries)..where((d) => d.id.equals(id))).write(
        DeliveriesCompanion(
          status: const Value('Failed'),
          failureReason: Value(reason.code),
          note: Value(note),
        ),
      );
      await _outbox.enqueue(
        id: _uuid.v4(),
        type: failType,
        now: now,
        entityKey: 'delivery:$id',
        payload: {
          'deliveryId': id,
          'at': now.toUtc().toIso8601String(),
          'reason': reason.code,
          'note': note,
        },
      );
    });
  }

  /// Reorders today's open stops from [start]; done stops keep their place.
  Future<void> optimiseRoute(LatLng start) => _db.transaction(() async {
    final stops = await watchToday().first;
    final open = stops.where((d) => d.isOpen).toList();
    final order = planRoute(start, [
      for (final d in open)
        (
          id: d.id,
          position: d.latitude == null || d.longitude == null
              ? null
              : LatLng(d.latitude!, d.longitude!),
        ),
    ]);
    final firstOpen = stops.length - open.length;
    for (final (index, id) in order.indexed) {
      await (_db.update(_db.deliveries)..where((d) => d.id.equals(id))).write(
        DeliveriesCompanion(routeOrder: Value(firstOpen + index + 1)),
      );
    }
    for (final (index, d) in stops.where((d) => !d.isOpen).indexed) {
      await (_db.update(_db.deliveries)..where((x) => x.id.equals(d.id))).write(
        DeliveriesCompanion(routeOrder: Value(index + 1)),
      );
    }
  });

  String _today() {
    final now = _clock();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }
}
