import 'dart:async';

import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/location/location_pings.dart';
import 'package:field_sales/core/location/location_tracker.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/outbox/outbox_processor.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_api.dart';
import 'package:field_sales/features/visits/data/visits_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/fake_field_server.dart';
import '../../helpers/fakes.dart';
import '../../helpers/sync_fixtures.dart';

Fix fix(double lat, DateTime at, {double accuracy = 10}) =>
    (position: LatLng(lat, 29), at: at, accuracy: accuracy);

void main() {
  group('shouldRecord', () {
    test('first fix, a minute later, or 50 m away', () {
      final first = fix(41, testNow);

      expect(shouldRecord(null, first), isTrue);
      expect(
        shouldRecord(
          first,
          fix(41.0001, testNow.add(const Duration(seconds: 20))),
        ),
        isFalse,
        reason: '11 m and 20 s',
      );
      expect(
        shouldRecord(
          first,
          fix(41.001, testNow.add(const Duration(seconds: 20))),
        ),
        isTrue,
        reason: '111 m',
      );
      expect(
        shouldRecord(first, fix(41, testNow.add(const Duration(minutes: 1)))),
        isTrue,
      );
    });

    test('drops fixes too inaccurate to use', () {
      expect(shouldRecord(null, fix(41, testNow, accuracy: 500)), isFalse);
    });
  });

  group('offline accumulation', () {
    late AppDatabase db;
    late FakeFieldServer server;
    late LocationPingStore pings;
    late OutboxProcessor processor;
    late DateTime now;

    setUp(() {
      db = memoryDatabase();
      server = FakeFieldServer();
      pings = LocationPingStore(db);
      now = testNow.add(const Duration(hours: 1));
      processor = OutboxProcessor(
        db: db,
        api: SyncApi(server.client()),
        handlers: const {},
        clock: () => now,
      );
    });
    tearDown(() => db.close());

    Future<void> push() async {
      await pings.flushToOutbox(testNow);
      await processor.call();
    }

    test('an hour offline leaves as one batch, each ping once', () async {
      for (var i = 0; i < 60; i++) {
        await pings.record(
          fix(41 + i / 1000, testNow.add(Duration(minutes: i))),
        );
      }
      server.online = false;
      await expectLater(push(), throwsA(isA<NetworkFailure>()));
      expect(server.locationPoints, 0);

      server.online = true;
      now = now.add(const Duration(minutes: 1));
      await push();

      expect(server.locationPoints, 60);
      expect(await db.select(db.outboxEntries).get(), isEmpty);
      final unsent = await (db.select(
        db.locationPings,
      )..where((p) => p.sent.equals(false))).get();
      expect(unsent, isEmpty);
    });

    test('visits check in and out offline, then go in order', () async {
      await PullApplier(db).apply(
        page(
          customers: [customerJson(1)],
          visits: [
            {
              'id': 5,
              'customerId': 1,
              'plannedDate':
                  '${DateTime.now().year.toString().padLeft(4, '0')}-'
                  '${DateTime.now().month.toString().padLeft(2, '0')}-'
                  '${DateTime.now().day.toString().padLeft(2, '0')}',
              'sequence': 1,
              'status': 'Planned',
            },
          ],
        ),
        now: testNow,
      );
      final visits = VisitsRepository(db);

      await visits.checkIn(5, position: const LatLng(38.4, 27.1));
      await visits.checkOut(5, note: 'Yeni ürün sunuldu');

      final [plan] = await visits.watchToday().first;
      expect(plan.visit.status, 'Completed');
      expect(plan.customer!.name, 'Kahveci Endüstri');
      final types = (await db.select(db.outboxEntries).get()).map(
        (e) => e.type,
      );
      expect(types, [
        VisitsRepository.checkInType,
        VisitsRepository.checkOutType,
      ]);

      await processor.call();

      expect(server.received, hasLength(2));
      expect(await db.select(db.outboxEntries).get(), isEmpty);
    });
  });

  group('tracker', () {
    test('records filtered fixes only while the shift is on', () async {
      final db = memoryDatabase();
      final fixes = StreamController<Fix>();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          fixStreamProvider.overrideWithValue(() => fixes.stream),
          locationPermissionProvider.overrideWithValue(() async => true),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await fixes.close();
        await db.close();
      });
      final tracker = container.read(locationTrackerProvider.notifier);

      await tracker.start();
      expect(container.read(locationTrackerProvider), TrackingState.on);
      fixes
        ..add(fix(41, testNow))
        ..add(fix(41.00001, testNow.add(const Duration(seconds: 5))))
        ..add(fix(41.01, testNow.add(const Duration(seconds: 10))));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tracker.stop();
      fixes.add(fix(42, testNow.add(const Duration(minutes: 5))));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(await db.select(db.locationPings).get(), hasLength(2));
    });

    test('denied permission keeps the app working without location', () async {
      final container = ProviderContainer(
        overrides: [
          locationPermissionProvider.overrideWithValue(() async => false),
        ],
      );
      addTearDown(container.dispose);

      await container.read(locationTrackerProvider.notifier).start();

      expect(container.read(locationTrackerProvider), TrackingState.denied);
    });
  });
}
