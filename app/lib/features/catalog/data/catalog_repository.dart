import 'package:drift/drift.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/util/search.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'catalog_repository.g.dart';

typedef ProductWithStock = ({Product product, int stock});

typedef WarehouseStock = ({Warehouse warehouse, int quantity});

class CatalogRepository {
  CatalogRepository(this._db);

  static const listLimit = 200;

  final AppDatabase _db;

  Stream<List<ProductWithStock>> watchProducts(String query) {
    final key = searchKey([query]);
    final total = _db.stockLevels.quantity.sum();
    final select =
        _db.select(_db.products).join([
            leftOuterJoin(
              _db.stockLevels,
              _db.stockLevels.productId.equalsExp(_db.products.id),
            ),
          ])
          ..addColumns([total])
          ..where(_db.products.isActive.equals(true))
          ..groupBy([_db.products.id])
          ..orderBy([OrderingTerm.asc(_db.products.name)])
          ..limit(listLimit);
    if (key.isNotEmpty) {
      select.where(
        _db.products.searchKey.like('%$key%') |
            _db.products.barcode.equals(query),
      );
    }
    return select.watch().map(
      (rows) => [
        for (final row in rows)
          (product: row.readTable(_db.products), stock: row.read(total) ?? 0),
      ],
    );
  }

  Future<Product?> findByBarcode(String barcode) => (_db.select(
    _db.products,
  )..where((p) => p.barcode.equals(barcode))).getSingleOrNull();

  Stream<List<WarehouseStock>> watchStock(int productId) {
    final select = _db.select(_db.warehouses).join([
      leftOuterJoin(
        _db.stockLevels,
        _db.stockLevels.warehouseId.equalsExp(_db.warehouses.id) &
            _db.stockLevels.productId.equals(productId),
      ),
    ])..orderBy([OrderingTerm.asc(_db.warehouses.code)]);
    return select.watch().map(
      (rows) => [
        for (final row in rows)
          (
            warehouse: row.readTable(_db.warehouses),
            quantity: row.readTableOrNull(_db.stockLevels)?.quantity ?? 0,
          ),
      ],
    );
  }
}

@Riverpod(keepAlive: true)
CatalogRepository catalogRepository(Ref ref) =>
    CatalogRepository(ref.watch(appDatabaseProvider));

@riverpod
Stream<List<ProductWithStock>> products(Ref ref, String query) =>
    ref.watch(catalogRepositoryProvider).watchProducts(query);

@riverpod
Stream<List<WarehouseStock>> productStock(Ref ref, int productId) =>
    ref.watch(catalogRepositoryProvider).watchStock(productId);
