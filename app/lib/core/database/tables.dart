import 'package:drift/drift.dart';

// Money columns are integer kuruş: floating point never touches totals.

class Warehouses extends Table {
  IntColumn get id => integer()();
  TextColumn get code => text()();
  TextColumn get name => text()();
  TextColumn get city => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'customers_name', columns: {#name})
class Customers extends Table {
  IntColumn get id => integer()();
  TextColumn get code => text()();
  TextColumn get name => text()();

  /// Accent- and case-folded name/code/city for Turkish-aware search;
  /// SQLite LIKE only folds ASCII.
  TextColumn get searchKey => text()();
  TextColumn get city => text()();
  TextColumn get address => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get email => text().nullable()();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  IntColumn get creditLimitCents => integer()();
  IntColumn get balanceCents => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'products_barcode', columns: {#barcode})
@TableIndex(name: 'products_name', columns: {#name})
class Products extends Table {
  IntColumn get id => integer()();
  TextColumn get sku => text()();
  TextColumn get barcode => text().nullable()();
  TextColumn get name => text()();
  TextColumn get searchKey => text()();
  TextColumn get category => text()();
  TextColumn get unit => text()();
  IntColumn get unitPriceCents => integer()();
  BoolColumn get isActive => boolean()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class StockLevels extends Table {
  IntColumn get productId => integer()();
  IntColumn get warehouseId => integer()();
  IntColumn get quantity => integer()();

  @override
  Set<Column<Object>> get primaryKey => {productId, warehouseId};
}

/// Orders from the server and orders taken on the device share one table.
/// A device order has a [clientRequestId] (its idempotency key) and no
/// [serverId] until the server confirms it.
@TableIndex(name: 'orders_customer', columns: {#customerId, #orderDate})
class Orders extends Table {
  IntColumn get localId => integer().autoIncrement()();
  IntColumn get serverId => integer().nullable().unique()();
  TextColumn get clientRequestId => text().nullable().unique()();
  TextColumn get orderNumber => text().nullable()();
  IntColumn get customerId => integer()();
  IntColumn get warehouseId => integer()();
  DateTimeColumn get orderDate => dateTime()();

  /// Server-side lifecycle: Draft, Confirmed, Shipped, Delivered, Cancelled.
  TextColumn get status => text()();

  /// Device-side delivery state, see `OrderSyncState`.
  TextColumn get syncState => text()();
  IntColumn get totalCents => integer()();
  TextColumn get note => text().nullable()();
  TextColumn get lastError => text().nullable()();
}

class OrderLines extends Table {
  IntColumn get orderLocalId =>
      integer().references(Orders, #localId, onDelete: KeyAction.cascade)();
  IntColumn get productId => integer()();
  TextColumn get productName => text()();
  IntColumn get quantity => integer()();
  IntColumn get unitPriceCents => integer()();
  RealColumn get discountRate => real()();
  IntColumn get lineTotalCents => integer()();
  IntColumn get shortQuantity => integer().withDefault(const Constant(0))();

  /// Server price when it differs from what the rep saw (price_changed).
  IntColumn get serverUnitPriceCents => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {orderLocalId, productId};
}

@TableIndex(name: 'visits_date', columns: {#plannedDate, #sequence})
class Visits extends Table {
  IntColumn get id => integer()();
  IntColumn get customerId => integer()();
  TextColumn get plannedDate => text()();
  IntColumn get sequence => integer()();
  TextColumn get status => text()();
  DateTimeColumn get checkInAt => dateTime().nullable()();
  DateTimeColumn get checkOutAt => dateTime().nullable()();
  TextColumn get note => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'deliveries_date', columns: {#plannedDate, #sequence})
class Deliveries extends Table {
  IntColumn get id => integer()();
  IntColumn get orderId => integer()();
  TextColumn get orderNumber => text()();
  TextColumn get plannedDate => text()();
  IntColumn get sequence => integer()();

  /// Device-side stop order after "optimize route"; null = server sequence.
  IntColumn get routeOrder => integer().nullable()();
  TextColumn get status => text()();
  TextColumn get customerName => text()();
  TextColumn get address => text().nullable()();
  TextColumn get city => text().nullable()();
  TextColumn get phone => text().nullable()();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  TextColumn get itemsJson => text()();
  DateTimeColumn get deliveredAt => dateTime().nullable()();
  TextColumn get failureReason => text().nullable()();
  TextColumn get recipientName => text().nullable()();
  TextColumn get note => text().nullable()();
  BoolColumn get hasProof => boolean().withDefault(const Constant(false))();
  TextColumn get photoPath => text().nullable()();
  TextColumn get signaturePath => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Pending writes. A row is inserted in the same transaction as the local
/// change it describes, so a change can never exist without its outbox entry.
@TableIndex(name: 'outbox_status', columns: {#status, #createdAt})
class OutboxEntries extends Table {
  /// Client UUID; doubles as the server-side idempotency key.
  TextColumn get id => text()();
  TextColumn get type => text()();
  TextColumn get payload => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get status => text()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();
  TextColumn get lastError => text().nullable()();

  /// Row the entry changes, e.g. `visit:5`. Pull skips rows with unsent
  /// entries so a stale server copy never overwrites a pending local edit.
  TextColumn get entityKey => text().nullable()();

  /// Extra server answer for conflicts (e.g. new prices), JSON.
  TextColumn get conflictJson => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'pings_unsent', columns: {#sent, #recordedAt})
class LocationPings extends Table {
  TextColumn get id => text()();
  DateTimeColumn get recordedAt => dateTime()();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  RealColumn get accuracy => real()();
  BoolColumn get sent => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SyncMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
