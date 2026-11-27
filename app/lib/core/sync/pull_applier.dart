import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/util/money.dart';
import 'package:field_sales/core/util/search.dart';
import 'package:field_sales/features/orders/domain/order_sync_state.dart';

typedef Json = Map<String, dynamic>;

/// Writes one `/sync/changes` page into the local database.
///
/// Everything, including the new cursor, goes into one transaction: if the
/// app dies halfway the cursor is not advanced and the page is simply pulled
/// again. Upserts make that replay harmless.
final class PullApplier {
  const PullApplier(this._db);

  static const cursorKey = 'sync.cursor';
  static const lastPullKey = 'sync.lastPullAt';

  final AppDatabase _db;

  Future<void> apply(Json page, {required DateTime now}) =>
      _db.transaction(() async {
        final pending = await _pendingEntityKeys();

        await _db.batch((b) {
          b
            ..insertAllOnConflictUpdate(
              _db.warehouses,
              _list(page['warehouses']).map(_warehouse),
            )
            ..insertAllOnConflictUpdate(
              _db.customers,
              _list(page['customers']).map(_customer),
            )
            ..insertAllOnConflictUpdate(
              _db.products,
              _list(page['products']).map(_product),
            )
            ..insertAllOnConflictUpdate(
              _db.stockLevels,
              _list(page['stock']).map(_stock),
            )
            ..insertAllOnConflictUpdate(
              _db.visits,
              _list(
                page['visits'],
              ).where((v) => !pending.contains('visit:${v['id']}')).map(_visit),
            )
            ..insertAllOnConflictUpdate(
              _db.deliveries,
              _list(page['deliveries'])
                  .where((d) => !pending.contains('delivery:${d['id']}'))
                  .map(_delivery),
            );
        });

        for (final order in _list(page['orders'])) {
          await _mergeOrder(order);
        }
        await _applyTombstones(_list(page['tombstones']));

        await _db.setMeta(cursorKey, page['cursor'] as String);
        await _db.setMeta(lastPullKey, now.toUtc().toIso8601String());
      });

  Future<Set<String>> _pendingEntityKeys() async {
    final rows =
        await (_db.selectOnly(_db.outboxEntries)
              ..addColumns([_db.outboxEntries.entityKey])
              ..where(_db.outboxEntries.entityKey.isNotNull()))
            .get();
    return rows.map((r) => r.read(_db.outboxEntries.entityKey)!).toSet();
  }

  /// A server order replaces the device copy with the same server id or the
  /// same idempotency key, so a device order becomes "the" order once the
  /// server has it, without a duplicate row.
  Future<void> _mergeOrder(Json json) async {
    final serverId = json['id'] as int;
    final clientRequestId = json['clientRequestId'] as String?;
    final existing =
        await (_db.select(_db.orders)..where(
              (o) =>
                  o.serverId.equals(serverId) |
                  (clientRequestId == null
                      ? const Constant(false)
                      : o.clientRequestId.equals(clientRequestId)),
            ))
            .getSingleOrNull();

    final row = OrdersCompanion(
      serverId: Value(serverId),
      clientRequestId: Value(clientRequestId),
      orderNumber: Value(json['orderNumber'] as String?),
      customerId: Value(json['customerId'] as int),
      warehouseId: Value(json['warehouseId'] as int),
      orderDate: Value(DateTime.parse(json['orderDate'] as String)),
      status: Value(json['status'] as String),
      syncState: Value(OrderSyncState.synced.name),
      totalCents: Value(toCents(json['totalAmount'] as num)),
      lastError: const Value(null),
    );

    final localId = existing == null
        ? await _db.into(_db.orders).insert(row)
        : existing.localId;
    if (existing != null) {
      await (_db.update(
        _db.orders,
      )..where((o) => o.localId.equals(localId))).write(row);
    }

    await (_db.delete(
      _db.orderLines,
    )..where((l) => l.orderLocalId.equals(localId))).go();
    await _db.batch(
      (b) => b.insertAll(
        _db.orderLines,
        _list(json['lines']).map((l) => _line(localId, l)),
      ),
    );
  }

  Future<void> _applyTombstones(List<Json> tombstones) async {
    for (final t in tombstones) {
      final id = t['id'] as int;
      switch (t['entity']) {
        case 'customer':
          await (_db.delete(_db.customers)..where((c) => c.id.equals(id))).go();
        case 'product':
          await (_db.delete(_db.products)..where((p) => p.id.equals(id))).go();
          await (_db.delete(
            _db.stockLevels,
          )..where((s) => s.productId.equals(id))).go();
        case 'visit':
          await (_db.delete(_db.visits)..where((v) => v.id.equals(id))).go();
        case 'delivery':
          await (_db.delete(
            _db.deliveries,
          )..where((d) => d.id.equals(id))).go();
      }
    }
  }

  static List<Json> _list(Object? raw) =>
      raw is List ? raw.cast<Json>() : const [];

  static WarehousesCompanion _warehouse(Json j) => WarehousesCompanion.insert(
    id: Value(j['id'] as int),
    code: j['code'] as String,
    name: j['name'] as String,
    city: j['city'] as String,
  );

  static CustomersCompanion _customer(Json j) => CustomersCompanion.insert(
    id: Value(j['id'] as int),
    code: j['code'] as String,
    name: j['name'] as String,
    searchKey: searchKey([
      j['name'] as String?,
      j['code'] as String?,
      j['city'] as String?,
    ]),
    city: j['city'] as String,
    address: Value(j['address'] as String?),
    phone: Value(j['phone'] as String?),
    email: Value(j['email'] as String?),
    latitude: Value((j['latitude'] as num?)?.toDouble()),
    longitude: Value((j['longitude'] as num?)?.toDouble()),
    creditLimitCents: toCents(j['creditLimit'] as num? ?? 0),
    balanceCents: toCents(j['balance'] as num? ?? 0),
  );

  static ProductsCompanion _product(Json j) => ProductsCompanion.insert(
    id: Value(j['id'] as int),
    sku: j['sku'] as String,
    barcode: Value(j['barcode'] as String?),
    name: j['name'] as String,
    searchKey: searchKey([
      j['name'] as String?,
      j['sku'] as String?,
      j['barcode'] as String?,
    ]),
    category: j['category'] as String? ?? '',
    unit: j['unit'] as String? ?? '',
    unitPriceCents: toCents(j['unitPrice'] as num? ?? 0),
    isActive: j['isActive'] as bool? ?? true,
  );

  static StockLevelsCompanion _stock(Json j) => StockLevelsCompanion.insert(
    productId: j['productId'] as int,
    warehouseId: j['warehouseId'] as int,
    quantity: (j['quantity'] as num).toInt(),
  );

  static OrderLinesCompanion _line(int localId, Json j) =>
      OrderLinesCompanion.insert(
        orderLocalId: localId,
        productId: j['productId'] as int,
        productName: j['productName'] as String? ?? '',
        quantity: j['quantity'] as int,
        unitPriceCents: toCents(j['unitPrice'] as num),
        discountRate: (j['discountRate'] as num? ?? 0).toDouble(),
        lineTotalCents: toCents(j['lineTotal'] as num),
        shortQuantity: Value(j['shortQuantity'] as int? ?? 0),
      );

  static VisitsCompanion _visit(Json j) => VisitsCompanion.insert(
    id: Value(j['id'] as int),
    customerId: j['customerId'] as int,
    plannedDate: j['plannedDate'] as String,
    sequence: j['sequence'] as int,
    status: j['status'] as String,
    checkInAt: Value(_date(j['checkInAt'])),
    checkOutAt: Value(_date(j['checkOutAt'])),
    note: Value(j['note'] as String?),
  );

  static DeliveriesCompanion _delivery(Json j) => DeliveriesCompanion.insert(
    id: Value(j['id'] as int),
    orderId: j['orderId'] as int,
    orderNumber: j['orderNumber'] as String,
    plannedDate: j['plannedDate'] as String,
    sequence: j['sequence'] as int,
    status: j['status'] as String,
    customerName: j['customerName'] as String,
    address: Value(j['address'] as String?),
    city: Value(j['city'] as String?),
    phone: Value(j['phone'] as String?),
    latitude: Value((j['latitude'] as num?)?.toDouble()),
    longitude: Value((j['longitude'] as num?)?.toDouble()),
    itemsJson: jsonEncode(j['items'] ?? const []),
    deliveredAt: Value(_date(j['deliveredAt'])),
    failureReason: Value(j['failureReason'] as String?),
    recipientName: Value(j['recipientName'] as String?),
    note: Value(j['note'] as String?),
    hasProof: Value(j['hasProof'] as bool? ?? false),
  );

  static DateTime? _date(Object? raw) =>
      raw is String ? DateTime.parse(raw) : null;
}
