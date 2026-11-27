import 'package:drift/drift.dart' hide isNull;
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';
import '../../helpers/sync_fixtures.dart';

void main() {
  late AppDatabase db;
  late PullApplier applier;

  setUp(() {
    db = memoryDatabase();
    applier = PullApplier(db);
  });
  tearDown(() => db.close());

  test('stores rows as kuruş and advances the cursor', () async {
    await applier.apply(
      page(
        customers: [customerJson(1)],
        products: [productJson(3)],
        stock: [
          {'productId': 3, 'warehouseId': 1, 'quantity': 40},
        ],
      ),
      now: testNow,
    );

    final customer = await db.select(db.customers).getSingle();
    final product = await db.select(db.products).getSingle();
    expect(customer.balanceCents, 125050);
    expect(customer.searchKey, contains('izmir'));
    expect(product.unitPriceCents, 12990);
    expect(await db.meta(PullApplier.cursorKey), '0000000000000010');
  });

  test('replayed page is harmless and updates win', () async {
    await applier.apply(page(products: [productJson(3)]), now: testNow);
    await applier.apply(
      page(products: [productJson(3, price: 149.9)]),
      now: testNow,
    );

    final rows = await db.select(db.products).get();
    expect(rows.single.unitPriceCents, 14990);
  });

  test('tombstones remove rows', () async {
    await applier.apply(
      page(customers: [customerJson(1), customerJson(2)]),
      now: testNow,
    );
    await applier.apply(
      page(
        tombstones: [
          {'entity': 'customer', 'id': 2},
        ],
      ),
      now: testNow,
    );

    final ids = (await db.select(db.customers).get()).map((c) => c.id);
    expect(ids, [1]);
  });

  test('a visit with an unsent local edit is not overwritten', () async {
    Map<String, dynamic> visit(String status) => {
      'id': 5,
      'customerId': 1,
      'plannedDate': '2026-11-27',
      'sequence': 1,
      'status': status,
    };
    await applier.apply(page(visits: [visit('Planned')]), now: testNow);
    await (db.update(
      db.visits,
    )..where((v) => v.id.equals(5))).write(
      const VisitsCompanion(status: Value('CheckedIn')),
    );
    await db
        .into(db.outboxEntries)
        .insert(
          OutboxEntriesCompanion.insert(
            id: 'op-1',
            type: 'visit.checkIn',
            payload: '{}',
            createdAt: testNow,
            status: 'pending',
            entityKey: const Value('visit:5'),
          ),
        );

    await applier.apply(page(visits: [visit('Planned')]), now: testNow);

    final stored = await db.select(db.visits).getSingle();
    expect(stored.status, 'CheckedIn');
  });

  test('server order replaces the device copy with the same key', () async {
    final localId = await db
        .into(db.orders)
        .insert(
          OrdersCompanion.insert(
            clientRequestId: const Value('key-1'),
            customerId: 1,
            warehouseId: 1,
            orderDate: testNow,
            status: 'Draft',
            syncState: 'pending',
            totalCents: 100,
          ),
        );

    await applier.apply(
      page(
        orders: [
          {
            'id': 901,
            'orderNumber': 'SM-2026-000001',
            'clientRequestId': 'key-1',
            'customerId': 1,
            'warehouseId': 1,
            'orderDate': '2026-11-27T09:00:00Z',
            'status': 'Confirmed',
            'totalAmount': 1299,
            'lines': [
              {
                'productId': 3,
                'productName': 'Ürün 3',
                'quantity': 10,
                'unitPrice': 129.9,
                'discountRate': 0,
                'lineTotal': 1299,
                'shortQuantity': 4,
              },
            ],
          },
        ],
      ),
      now: testNow,
    );

    final order = await db.select(db.orders).getSingle();
    expect(order.localId, localId);
    expect(order.serverId, 901);
    expect(order.syncState, 'synced');
    final line = await db.select(db.orderLines).getSingle();
    expect(line.shortQuantity, 4);
  });
}
