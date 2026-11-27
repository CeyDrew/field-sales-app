import 'package:drift/drift.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:field_sales/core/outbox/outbox_processor.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_api.dart';
import 'package:field_sales/core/util/money.dart';
import 'package:field_sales/features/orders/domain/order_sync_state.dart';
import 'package:uuid/uuid.dart';

typedef DraftLine = ({Product product, int quantity});

typedef OrderWithLines = ({Order order, List<OrderLine> lines});

enum OrderFilter { all, open, problems }

class OrdersRepository {
  OrdersRepository(this._db, {DateTime Function()? clock, Uuid? uuid})
    : _outbox = Outbox(_db),
      _clock = clock ?? DateTime.now,
      _uuid = uuid ?? const Uuid();

  static const createType = 'order.create';

  final AppDatabase _db;
  final Outbox _outbox;
  final DateTime Function() _clock;
  final Uuid _uuid;

  /// Saves the order and its outbox entry atomically. The client UUID is
  /// both the outbox id and the server's Idempotency-Key.
  Future<int> place({
    required int customerId,
    required int warehouseId,
    required List<DraftLine> lines,
    String? note,
  }) {
    if (lines.isEmpty) throw ArgumentError('order without lines');
    final key = _uuid.v4();
    final now = _clock();
    return _db.transaction(() async {
      final localId = await _db
          .into(_db.orders)
          .insert(
            OrdersCompanion.insert(
              clientRequestId: Value(key),
              customerId: customerId,
              warehouseId: warehouseId,
              orderDate: now.toUtc(),
              status: 'Draft',
              syncState: OrderSyncState.pending.name,
              totalCents: lines.fold(
                0,
                (sum, l) =>
                    sum +
                    lineTotalCents(l.quantity, l.product.unitPriceCents, 0),
              ),
              note: Value(note),
            ),
          );
      await _db.batch(
        (b) => b.insertAll(_db.orderLines, [
          for (final l in lines)
            OrderLinesCompanion.insert(
              orderLocalId: localId,
              productId: l.product.id,
              productName: l.product.name,
              quantity: l.quantity,
              unitPriceCents: l.product.unitPriceCents,
              discountRate: 0,
              lineTotalCents: lineTotalCents(
                l.quantity,
                l.product.unitPriceCents,
                0,
              ),
            ),
        ]),
      );
      await _outbox.enqueue(
        id: key,
        type: createType,
        payload: await _payload(localId),
        now: now,
        entityKey: 'order:$localId',
      );
      return localId;
    });
  }

  /// The rep accepts the server's new prices: lines and total are updated
  /// and the same outbox entry (same idempotency key) is queued again.
  Future<void> acceptNewPrices(int localId) => _db.transaction(() async {
    final (:order, :lines) = await _load(localId);
    for (final line in lines) {
      final price = line.serverUnitPriceCents ?? line.unitPriceCents;
      await (_db.update(_db.orderLines)..where(
            (l) =>
                l.orderLocalId.equals(localId) &
                l.productId.equals(line.productId),
          ))
          .write(
            OrderLinesCompanion(
              unitPriceCents: Value(price),
              lineTotalCents: Value(
                lineTotalCents(line.quantity, price, line.discountRate),
              ),
              serverUnitPriceCents: const Value(null),
            ),
          );
    }
    final updated = await _load(localId);
    await (_db.update(
      _db.orders,
    )..where((o) => o.localId.equals(localId))).write(
      OrdersCompanion(
        syncState: Value(OrderSyncState.pending.name),
        totalCents: Value(
          updated.lines.fold(0, (sum, l) => sum + l.lineTotalCents),
        ),
        lastError: const Value(null),
      ),
    );
    await _outbox.requeue(
      order.clientRequestId!,
      payload: await _payload(localId),
    );
  });

  /// Drops an order the server does not have yet. If an earlier attempt did
  /// reach the server, the next pull brings it back as the server's order.
  Future<void> cancel(int localId) => _db.transaction(() async {
    final (:order, lines: _) = await _load(localId);
    if (order.clientRequestId case final key?) await _outbox.remove(key);
    await (_db.update(
      _db.orders,
    )..where((o) => o.localId.equals(localId))).write(
      OrdersCompanion(syncState: Value(OrderSyncState.cancelled.name)),
    );
  });

  Stream<List<Order>> watchOrders(OrderFilter filter) {
    final select = _db.select(_db.orders)
      ..orderBy([(o) => OrderingTerm.desc(o.orderDate)])
      ..limit(300);
    switch (filter) {
      case OrderFilter.all:
        break;
      case OrderFilter.open:
        select.where((o) => o.syncState.equals(OrderSyncState.pending.name));
      case OrderFilter.problems:
        select.where(
          (o) => o.syncState.isIn([
            OrderSyncState.priceChanged.name,
            OrderSyncState.rejected.name,
          ]),
        );
    }
    return select.watch();
  }

  Stream<OrderWithLines?> watchOrder(int localId) {
    final order = (_db.select(
      _db.orders,
    )..where((o) => o.localId.equals(localId))).watchSingleOrNull();
    return order.asyncMap(
      (o) async => o == null ? null : (order: o, lines: await _lines(localId)),
    );
  }

  Future<OrderWithLines> _load(int localId) async => (
    order: await (_db.select(
      _db.orders,
    )..where((o) => o.localId.equals(localId))).getSingle(),
    lines: await _lines(localId),
  );

  Future<List<OrderLine>> _lines(int localId) => (_db.select(
    _db.orderLines,
  )..where((l) => l.orderLocalId.equals(localId))).get();

  Future<Map<String, dynamic>> _payload(int localId) async {
    final (:order, :lines) = await _load(localId);
    return {
      'customerId': order.customerId,
      'warehouseId': order.warehouseId,
      'note': order.note,
      'lines': [
        for (final l in lines)
          {
            'productId': l.productId,
            'quantity': l.quantity,
            'unitPrice': fromCents(l.unitPriceCents),
            'discountRate': l.discountRate,
          },
      ],
    };
  }
}

/// Applies the server's answer to an `order.create` entry.
final class OrderResultHandler extends OutboxResultHandler {
  const OrderResultHandler(this._db);

  final AppDatabase _db;

  @override
  Future<void> onApplied(OutboxEntry entry, Map<String, dynamic>? data) async {
    if (data?['order'] case final Map<String, dynamic> order) {
      await PullApplier(_db).mergeOrder(order);
    }
  }

  @override
  Future<void> onConflict(OutboxEntry entry, PushResult result) async {
    final order = await _byKey(entry.id);
    if (order == null) return;
    final lines = (result.data?['lines'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    for (final line in lines) {
      await (_db.update(_db.orderLines)..where(
            (l) =>
                l.orderLocalId.equals(order.localId) &
                l.productId.equals(line['productId'] as int),
          ))
          .write(
            OrderLinesCompanion(
              serverUnitPriceCents: Value(toCents(line['unitPrice'] as num)),
            ),
          );
    }
    await _setState(order.localId, OrderSyncState.priceChanged, result.message);
  }

  @override
  Future<void> onRejected(OutboxEntry entry, String reason) async {
    final order = await _byKey(entry.id);
    if (order != null) {
      await _setState(order.localId, OrderSyncState.rejected, reason);
    }
  }

  Future<Order?> _byKey(String key) => (_db.select(
    _db.orders,
  )..where((o) => o.clientRequestId.equals(key))).getSingleOrNull();

  Future<void> _setState(int localId, OrderSyncState state, String? error) =>
      (_db.update(_db.orders)..where((o) => o.localId.equals(localId))).write(
        OrdersCompanion(syncState: Value(state.name), lastError: Value(error)),
      );
}
