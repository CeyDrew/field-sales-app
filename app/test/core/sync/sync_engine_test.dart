import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_api.dart';
import 'package:field_sales/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fakes.dart';
import '../../helpers/sync_fixtures.dart';

class _MockSyncApi extends Mock implements SyncApi {}

void main() {
  late AppDatabase db;
  late _MockSyncApi api;
  late List<String> calls;

  SyncEngine engine() => SyncEngine(
    db: db,
    api: api,
    clock: () => testNow,
    pusher: () async => calls.add('push'),
  );

  setUp(() {
    db = memoryDatabase();
    api = _MockSyncApi();
    calls = [];
  });
  tearDown(() => db.close());

  test('pushes first, then follows pages until hasMore is false', () async {
    when(() => api.changes(null)).thenAnswer((_) async {
      calls.add('pull 1');
      return page(cursor: 'A', hasMore: true, customers: [customerJson(1)]);
    });
    when(() => api.changes('A')).thenAnswer((_) async {
      calls.add('pull 2');
      return page(cursor: 'B', customers: [customerJson(2)]);
    });

    await engine().sync(userId: 'u1');

    expect(calls, ['push', 'pull 1', 'pull 2']);
    expect(await db.select(db.customers).get(), hasLength(2));
    expect(await db.meta(PullApplier.cursorKey), 'B');
  });

  test('a failed page leaves the cursor where it was', () async {
    when(
      () => api.changes(null),
    ).thenAnswer((_) async => page(cursor: 'A', hasMore: true));
    when(() => api.changes('A')).thenThrow(const NetworkFailure('offline'));

    await expectLater(
      engine().sync(userId: 'u1'),
      throwsA(isA<NetworkFailure>()),
    );
    expect(await db.meta(PullApplier.cursorKey), 'A');
  });

  test('concurrent triggers share one round', () async {
    when(() => api.changes(any())).thenAnswer((_) async {
      calls.add('pull');
      return page();
    });
    final sut = engine();

    await Future.wait([sut.sync(userId: 'u1'), sut.sync(userId: 'u1')]);

    expect(calls, ['push', 'pull']);
  });

  test('another user signing in starts from an empty database', () async {
    when(
      () => api.changes(any()),
    ).thenAnswer((_) async => page(customers: [customerJson(1)]));
    await engine().sync(userId: 'u1');
    when(() => api.changes(any())).thenAnswer((_) async => page());

    await engine().sync(userId: 'u2');

    expect(await db.select(db.customers).get(), isEmpty);
    expect(await db.meta(SyncEngine.ownerKey), 'u2');
  });
}
