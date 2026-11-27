import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:field_sales/core/outbox/outbox_processor.dart';
import 'package:field_sales/core/sync/sync_api.dart';
import 'package:field_sales/core/sync/sync_engine.dart';
import 'package:field_sales/core/util/search.dart';
import 'package:field_sales/features/orders/data/orders_repository.dart';
import 'package:field_sales/features/orders/domain/order_sync_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_field_server.dart';
import '../../helpers/fakes.dart';
import '../../helpers/sync_fixtures.dart';

void main() {
  late AppDatabase db;
  late FakeFieldServer server;
  late OrdersRepository orders;
  late DateTime now;
  late OutboxProcessor processor;
  late SyncEngine engine;

  Product product(int id, int priceCents) => Product(
    id: id,
    sku: 'SKU-$id',
    name: 'Ürün $id',
    searchKey: searchKey(['Ürün $id']),
    category: 'Gıda',
    unit: 'Adet',
    unitPriceCents: priceCents,
    isActive: true,
  );

  Future<Order> onlyOrder() => db.select(db.orders).getSingle();

  Future<List<OutboxEntry>> outbox() => db.select(db.outboxEntries).get();

  setUp(() {
    db = memoryDatabase();
    server = FakeFieldServer();
    now = testNow;
    final api = SyncApi(server.client());
    orders = OrdersRepository(db, clock: () => now);
    processor = OutboxProcessor(
      db: db,
      api: api,
      clock: () => now,
      random: Random(1),
      handlers: {OrdersRepository.createType: OrderResultHandler(db)},
    );
    engine = SyncEngine(db: db, api: api, pusher: processor.call);
  });
  tearDown(() => db.close());

  Future<int> placeOrder({int priceCents = 12990, int quantity = 10}) =>
      orders.place(
        customerId: 1,
        warehouseId: 1,
        lines: [(product: product(3, priceCents), quantity: quantity)],
      );

  test('order and outbox entry are written together', () async {
    await placeOrder();

    final order = await onlyOrder();
    final [entry] = await outbox();
    expect(entry.id, order.clientRequestId);
    expect(entry.status, OutboxStatus.pending.name);
    expect(order.syncState, OrderSyncState.pending.name);
  });

  test(
    'offline order goes out exactly once when the connection is back',
    () async {
      server.online = false;
      await placeOrder();

      await expectLater(
        engine.sync(userId: 'u1'),
        throwsA(isA<NetworkFailure>()),
      );
      final [failed] = await outbox();
      expect(failed.status, OutboxStatus.failed.name);
      expect(failed.attempts, 1);

      server.online = true;
      now = now.add(const Duration(minutes: 1));
      await engine.sync(userId: 'u1');

      expect(server.orders, hasLength(1));
      expect(await outbox(), isEmpty);
      final order = await onlyOrder();
      expect(order.syncState, OrderSyncState.synced.name);
      expect(order.orderNumber, startsWith('SM-'));
    },
  );

  test('lost response: resend is a duplicate, still one order', () async {
    await placeOrder();
    server.loseNextResponse = true;

    await expectLater(processor.call(), throwsA(isA<NetworkFailure>()));
    expect(server.orders, hasLength(1), reason: 'server applied it');

    now = now.add(const Duration(minutes: 1));
    await processor.call();

    final order = await onlyOrder();
    expect(server.received, hasLength(2), reason: 'sent twice');
    expect(server.orders, hasLength(1), reason: 'created once');
    expect(order.serverId, (server.orders.single['order'] as Map)['id']);
    expect(await db.select(db.orders).get(), hasLength(1));
  });

  test('failed entries wait for their backoff before resending', () async {
    server.online = false;
    await placeOrder();
    await expectLater(processor.call(), throwsA(isA<NetworkFailure>()));
    server.online = true;

    await processor.call();
    expect(server.received, isEmpty, reason: 'still backing off');

    now = now.add(const Duration(minutes: 1));
    await processor.call();
    expect(server.received, hasLength(1));
  });

  test(
    'price change waits for the rep, then resends with the same key',
    () async {
      server.prices[3] = 149.9;
      final localId = await placeOrder();

      await processor.call();

      final conflicted = await onlyOrder();
      final [entry] = await outbox();
      expect(conflicted.syncState, OrderSyncState.priceChanged.name);
      expect(entry.status, OutboxStatus.conflict.name);
      final line = await db.select(db.orderLines).getSingle();
      expect(line.serverUnitPriceCents, 14990);

      await orders.acceptNewPrices(localId);
      await processor.call();

      final order = await onlyOrder();
      expect(order.syncState, OrderSyncState.synced.name);
      expect(order.totalCents, 149900);
      expect(
        (server.orders.single['order'] as Map)['clientRequestId'],
        entry.id,
      );
    },
  );

  test('rejected entry keeps its reason and is not retried', () async {
    await Outbox(db).enqueue(
      id: 'op-x',
      type: 'unknown.op',
      payload: const {},
      now: now,
    );

    await processor.call();
    await processor.call();

    final [entry] = await outbox();
    expect(entry.status, OutboxStatus.rejected.name);
    expect(entry.lastError, contains('unknown type'));
    expect(server.received, ['op-x']);
  });

  test('entries stuck in sending after a crash are resent', () async {
    await placeOrder();
    await db
        .update(db.outboxEntries)
        .write(
          OutboxEntriesCompanion(status: Value(OutboxStatus.sending.name)),
        );

    await processor.call();

    expect(server.orders, hasLength(1));
    expect(await outbox(), isEmpty);
  });

  test('short stock is flagged on the line, never dropped', () async {
    await orders.place(
      customerId: 1,
      warehouseId: 1,
      lines: [(product: product(4, 4550), quantity: 5)],
    );

    await processor.call();

    final line = await db.select(db.orderLines).getSingle();
    expect(line.quantity, 5);
    expect(line.shortQuantity, 3);
  });

  test('backoff grows exponentially and is capped', () {
    final random = Random(7);
    final delays = [
      for (final n in [1, 2, 3, 10, 30]) backoff(n, random: random),
    ];

    expect(delays[0].inSeconds, inInclusiveRange(4, 6));
    expect(delays[1].inSeconds, inInclusiveRange(8, 12));
    expect(delays[2].inSeconds, inInclusiveRange(16, 24));
    expect(delays[4], lessThanOrEqualTo(const Duration(minutes: 18)));
    expect(delays[3], greaterThanOrEqualTo(const Duration(minutes: 12)));
  });
}
