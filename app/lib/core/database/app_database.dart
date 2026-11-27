import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:field_sales/core/database/tables.dart';

part 'app_database.drift.dart';

/// The single source of truth for every screen. Network code only writes
/// here; widgets only read from here.
@DriftDatabase(
  tables: [
    Warehouses,
    Customers,
    Products,
    StockLevels,
    Orders,
    OrderLines,
    Visits,
    Deliveries,
    OutboxEntries,
    LocationPings,
    SyncMeta,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  // The background sync isolate opens the same file; sharing routes both
  // through one connection instead of racing on SQLite locks.
  factory AppDatabase.open() => AppDatabase(
    driftDatabase(
      name: 'field_sales',
      native: const DriftNativeOptions(shareAcrossIsolates: true),
    ),
  );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<String?> meta(String key) async {
    final row = await (select(
      syncMeta,
    )..where((m) => m.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setMeta(String key, String value) => into(
    syncMeta,
  ).insertOnConflictUpdate(SyncMetaCompanion.insert(key: key, value: value));

  Stream<String?> watchMeta(String key) =>
      (select(syncMeta)..where((m) => m.key.equals(key)))
          .watchSingleOrNull()
          .map((row) => row?.value);

  /// Wipes all business data, e.g. when another user signs in.
  Future<void> clearAll() => transaction(() async {
    for (final table in allTables) {
      await delete(table).go();
    }
  });
}
