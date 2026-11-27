import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

AppDatabase memoryDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

Map<String, dynamic> customerJson(
  int id, {
  String name = 'Kahveci Endüstri',
  String city = 'İzmir',
  num balance = 1250.5,
}) => {
  'id': id,
  'code': 'C${id.toString().padLeft(5, '0')}',
  'name': name,
  'city': city,
  'address': 'Atatürk Cd. $id',
  'phone': '0232 000 00 $id',
  'email': null,
  'latitude': 38.42,
  'longitude': 27.14,
  'creditLimit': 50000,
  'balance': balance,
};

Map<String, dynamic> productJson(int id, {num price = 129.9}) => {
  'id': id,
  'sku': 'SKU-$id',
  'barcode': '869000000000$id',
  'name': 'Ürün $id',
  'category': 'Gıda',
  'unit': 'Adet',
  'unitPrice': price,
  'isActive': true,
};

Map<String, dynamic> page({
  String cursor = '0000000000000010',
  bool hasMore = false,
  List<Map<String, dynamic>> customers = const [],
  List<Map<String, dynamic>> products = const [],
  List<Map<String, dynamic>> stock = const [],
  List<Map<String, dynamic>> orders = const [],
  List<Map<String, dynamic>> visits = const [],
  List<Map<String, dynamic>> tombstones = const [],
}) => {
  'cursor': cursor,
  'hasMore': hasMore,
  'serverTime': '2026-11-27T09:00:00Z',
  'warehouses': [
    {'id': 1, 'code': 'IST', 'name': 'İstanbul Depo', 'city': 'İstanbul'},
  ],
  'customers': customers,
  'products': products,
  'stock': stock,
  'orders': orders,
  'visits': visits,
  'deliveries': <Map<String, dynamic>>[],
  'tombstones': tombstones,
};

/// Drift cancels stream queries on a zero timer; unmount the tree and let it
/// fire before closing, or the test binding reports a pending timer.
Future<void> disposeTree(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(Duration.zero);
  await tester.runAsync(db.close);
}
