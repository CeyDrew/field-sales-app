import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:field_sales/core/outbox/outbox_processor.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_api.dart';
import 'package:field_sales/features/deliveries/data/deliveries_repository.dart';
import 'package:field_sales/features/deliveries/data/proof_uploader.dart';
import 'package:field_sales/features/deliveries/domain/delivery_models.dart';
import 'package:field_sales/features/deliveries/domain/route_planner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/fakes.dart';
import '../../helpers/sync_fixtures.dart';

Map<String, dynamic> deliveryJson(
  int id, {
  int sequence = 1,
  double? lat,
  double? lng,
  String status = 'Assigned',
}) => {
  'id': id,
  'orderId': 100 + id,
  'orderNumber': 'SP-2026-000$id',
  'plannedDate': '2026-11-27',
  'sequence': sequence,
  'status': status,
  'customerName': 'Müşteri $id',
  'address': 'Adres $id',
  'city': 'İstanbul',
  'phone': null,
  'latitude': lat,
  'longitude': lng,
  'items': [
    {'productName': 'Ürün', 'quantity': 4, 'unit': 'Koli'},
  ],
};

void main() {
  group('route planner', () {
    const start = LatLng(41, 29);

    test('visits near stops first and beats the dispatch order', () {
      final stops = <Stop>[
        (id: 1, position: const LatLng(41.30, 29)),
        (id: 2, position: const LatLng(41.01, 29)),
        (id: 3, position: const LatLng(41.20, 29)),
        (id: 4, position: null),
        (id: 5, position: const LatLng(41.10, 29)),
      ];

      final order = planRoute(start, stops);

      expect(order, [2, 5, 3, 1, 4]);
      LatLng at(int id) => stops.firstWhere((s) => s.id == id).position!;
      final planned = routeLength(start, [
        for (final id in [2, 5, 3, 1]) at(id),
      ]);
      final dispatched = routeLength(start, [
        for (final id in [1, 2, 3, 5]) at(id),
      ]);
      expect(planned, lessThan(dispatched));
    });

    test('2-opt removes a crossing left by nearest neighbour', () {
      final stops = <Stop>[
        (id: 1, position: const LatLng(41, 29.10)),
        (id: 2, position: const LatLng(41.1, 29.11)),
        (id: 3, position: const LatLng(41.1, 29)),
        (id: 4, position: const LatLng(41, 29.12)),
      ];
      final order = planRoute(start, stops);
      final points = [
        for (final id in order) stops.firstWhere((s) => s.id == id).position!,
      ];
      final naive = routeLength(start, [for (final s in stops) s.position!]);

      expect(routeLength(start, points), lessThanOrEqualTo(naive));
    });
  });

  group('repository', () {
    late AppDatabase db;
    late DeliveriesRepository repo;

    setUp(() async {
      db = memoryDatabase();
      repo = DeliveriesRepository(db, clock: () => testNow);
      await PullApplier(db).apply(
        {
          ...page(),
          'deliveries': [
            deliveryJson(1, lat: 41.30, lng: 29),
            deliveryJson(2, sequence: 2, lat: 41.01, lng: 29),
          ],
        },
        now: testNow,
      );
    });
    tearDown(() => db.close());

    test('completing queues status and proof with the local change', () async {
      await repo.complete(
        id: 1,
        recipientName: 'Ali Veli',
        photoPath: '/p.jpg',
        signaturePath: '/s.png',
        position: const LatLng(41.3, 29),
      );

      final d = await repo.watchOne(1).first;
      expect(d!.deliveryStatus, DeliveryStatus.delivered);
      final entries = await db.select(db.outboxEntries).get();
      expect(entries.map((e) => e.type), [
        DeliveriesRepository.completeType,
        DeliveriesRepository.proofType,
      ]);
      expect(entries.map((e) => e.entityKey).toSet(), {'delivery:1'});
      final payload = jsonDecode(entries.first.payload) as Map;
      expect(payload['recipientName'], 'Ali Veli');
      expect(payload['latitude'], 41.3);
    });

    test('a pull does not undo an unsent delivery result', () async {
      await repo.fail(id: 2, reason: FailureReason.customerAbsent);

      await PullApplier(db).apply({
        ...page(),
        'deliveries': [deliveryJson(2, sequence: 2)],
      }, now: testNow);

      final d = await repo.watchOne(2).first;
      expect(d!.status, 'Failed');
      expect(d.failureReason, 'CustomerAbsent');
    });

    test('optimised route changes the list order', () async {
      expect((await repo.watchToday().first).map((d) => d.id), [1, 2]);

      await repo.optimiseRoute(const LatLng(41, 29));

      expect((await repo.watchToday().first).map((d) => d.id), [2, 1]);
    });
  });

  group('proof upload', () {
    late Directory dir;
    late AppDatabase db;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('proof');
      db = memoryDatabase();
    });
    tearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });

    Future<OutboxProcessor> processor(FakeHandler handler) async {
      final dio = Dio(BaseOptions(baseUrl: 'http://fake'))
        ..httpClientAdapter = FakeAdapter(handler);
      return OutboxProcessor(
        db: db,
        api: SyncApi(dio),
        handlers: const {},
        clock: () => testNow,
        directSenders: {
          DeliveriesRepository.proofType: ProofUploader(dio).call,
        },
      );
    }

    Future<void> queueProof({bool withFiles = true}) async {
      final photo = File('${dir.path}/p.jpg');
      final signature = File('${dir.path}/s.png');
      if (withFiles) {
        await photo.writeAsBytes([0xFF, 0xD8, 0xFF]);
        await signature.writeAsBytes([0x89, 0x50, 0x4E, 0x47]);
      }
      await Outbox(db).enqueue(
        id: 'proof-1',
        type: DeliveriesRepository.proofType,
        now: testNow,
        payload: {
          'deliveryId': 7,
          'photoPath': photo.path,
          'signaturePath': signature.path,
        },
      );
    }

    test('uploads photo and signature as multipart', () async {
      RequestOptions? sent;
      final sut = await processor((o) async {
        sent = o;
        return const FakeResponse(204);
      });
      await queueProof();

      await sut.call();

      expect(sent!.path, '/api/v1/field/deliveries/7/proof');
      final form = sent!.data as FormData;
      expect(form.files.map((f) => f.key), ['photo', 'signature']);
      expect(await db.select(db.outboxEntries).get(), isEmpty);
    });

    test('server error keeps the proof queued with backoff', () async {
      final sut = await processor((o) async => const FakeResponse(503));
      await queueProof();

      await expectLater(sut.call(), throwsA(anything));

      final entry = await db.select(db.outboxEntries).getSingle();
      expect(entry.status, OutboxStatus.failed.name);
      expect(entry.nextAttemptAt, isNotNull);
    });

    test('missing files are rejected instead of retried forever', () async {
      final sut = await processor((o) async => const FakeResponse(204));
      await queueProof(withFiles: false);

      await sut.call();

      final entry = await db.select(db.outboxEntries).getSingle();
      expect(entry.status, OutboxStatus.rejected.name);
    });
  });
}
