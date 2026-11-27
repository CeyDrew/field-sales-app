import 'package:drift/drift.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/util/search.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'customers_repository.g.dart';

class CustomersRepository {
  CustomersRepository(this._db);

  final AppDatabase _db;

  Stream<List<Customer>> watchAll(String query) {
    final key = searchKey([query]);
    final select = _db.select(_db.customers)
      ..orderBy([(c) => OrderingTerm.asc(c.name)]);
    if (key.isNotEmpty) select.where((c) => c.searchKey.like('%$key%'));
    return select.watch();
  }

  Stream<Customer?> watchOne(int id) => (_db.select(
    _db.customers,
  )..where((c) => c.id.equals(id))).watchSingleOrNull();

  Stream<List<Order>> watchRecentOrders(int customerId, {int limit = 10}) =>
      (_db.select(_db.orders)
            ..where((o) => o.customerId.equals(customerId))
            ..orderBy([(o) => OrderingTerm.desc(o.orderDate)])
            ..limit(limit))
          .watch();
}

@Riverpod(keepAlive: true)
CustomersRepository customersRepository(Ref ref) =>
    CustomersRepository(ref.watch(appDatabaseProvider));

@riverpod
Stream<List<Customer>> customers(Ref ref, String query) =>
    ref.watch(customersRepositoryProvider).watchAll(query);

@riverpod
Stream<Customer?> customer(Ref ref, int id) =>
    ref.watch(customersRepositoryProvider).watchOne(id);

@riverpod
Stream<List<Order>> customerOrders(Ref ref, int customerId) =>
    ref.watch(customersRepositoryProvider).watchRecentOrders(customerId);
