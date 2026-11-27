import 'dart:convert';

import 'package:dio/dio.dart';

import 'fakes.dart';

/// In-memory stand-in for erp-data-assistant's `/api/v1/field` with the
/// same idempotency rules: an operation id is applied at most once and a
/// repeated id gets the stored answer back as `duplicate`.
final class FakeFieldServer {
  final Map<int, double> prices = {3: 129.9, 4: 45.5};
  final Map<int, int> stock = {3: 100, 4: 2};
  final Map<int, String> productNames = {};
  final Map<String, Map<String, dynamic>> _orders = {};
  final Map<String, Map<String, dynamic>> _visits = {};
  final List<String> received = [];

  /// Customers the sync hands out; a field so tests can change them.
  List<Map<String, dynamic>> customers = [
    {
      'id': 1,
      'code': 'C00001',
      'name': 'Kahveci Endüstri',
      'city': 'İstanbul',
      'address': 'Bağdat Cd. 1',
      'phone': null,
      'email': null,
      'latitude': 40.97,
      'longitude': 29.06,
      'creditLimit': 50000,
      'balance': 1250.5,
    },
  ];
  int logins = 0;

  bool online = true;
  int locationPoints = 0;

  /// Applies the next push, then drops the connection before answering:
  /// the classic "did my order go through?" case.
  bool loseNextResponse = false;

  int _nextOrderId = 900;

  List<Map<String, dynamic>> get orders => _orders.values.toList();

  Dio client() =>
      Dio(BaseOptions(baseUrl: 'http://fake'))
        ..httpClientAdapter = FakeAdapter(_handle);

  Future<FakeResponse> _handle(RequestOptions options) async {
    if (!online) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    switch (options.path) {
      case '/api/v1/field/sync/push':
        final body = options.data is String
            ? jsonDecode(options.data as String)
            : options.data;
        final ops = ((body as Map)['operations'] as List)
            .cast<Map<String, dynamic>>();
        final results = [for (final op in ops) _apply(op)];
        if (loseNextResponse) {
          loseNextResponse = false;
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'connection reset',
          );
        }
        return FakeResponse(200, {'results': results});
      case '/api/v1/field/sync/changes':
        return FakeResponse(200, {
          'cursor':
              '00000000000000${_orders.length.toString().padLeft(2, '0')}',
          'hasMore': false,
          'warehouses': [
            {
              'id': 1,
              'code': 'IST',
              'name': 'İstanbul Depo',
              'city': 'İstanbul',
            },
          ],
          'customers': customers,
          'products': [
            for (final MapEntry(key: id, value: price) in prices.entries)
              {
                'id': id,
                'sku': 'SKU-$id',
                'barcode': '86900000000$id',
                'name': productNames[id] ?? 'Ürün $id',
                'category': 'Gıda',
                'unit': 'Adet',
                'unitPrice': price,
                'isActive': true,
              },
          ],
          'stock': [
            for (final MapEntry(key: id, value: qty) in stock.entries)
              {'productId': id, 'warehouseId': 1, 'quantity': qty},
          ],
          'orders': _orders.values.map((o) => o['order']).toList(),
        });
      case '/api/v1/auth/login' || '/api/v1/auth/refresh':
        logins++;
        final now = DateTime.now().toUtc();
        return FakeResponse(200, {
          'accessToken': 'access-$logins',
          'accessTokenExpiresAt': now
              .add(const Duration(minutes: 15))
              .toIso8601String(),
          'refreshToken': 'refresh-$logins',
          'refreshTokenExpiresAt': now
              .add(const Duration(days: 7))
              .toIso8601String(),
          'user': testUser.toJson(),
        });
      case '/api/v1/auth/logout':
        return const FakeResponse(204);
    }
    return const FakeResponse(404);
  }

  Map<String, dynamic> _apply(Map<String, dynamic> op) {
    final id = op['id'] as String;
    received.add(id);
    final payload = op['payload'] as Map<String, dynamic>;
    switch (op['type']) {
      case 'order.create':
        if (_orders[id] case final stored?) {
          return {'id': id, 'status': 'duplicate', 'data': stored};
        }
        final lines = (payload['lines'] as List).cast<Map<String, dynamic>>();
        final changed = [
          for (final l in lines)
            if (l['unitPrice'] != prices[l['productId']])
              {
                'productId': l['productId'],
                'clientUnitPrice': l['unitPrice'],
                'unitPrice': prices[l['productId']],
              },
        ];
        if (changed.isNotEmpty) {
          return {
            'id': id,
            'status': 'conflict',
            'code': 'price_changed',
            'data': {'lines': changed},
          };
        }
        final serverId = _nextOrderId++;
        final orderLines = [
          for (final l in lines)
            {
              'productId': l['productId'],
              'productName':
                  productNames[l['productId']] ?? 'Ürün ${l['productId']}',
              'quantity': l['quantity'],
              'unitPrice': l['unitPrice'],
              'discountRate': 0,
              'lineTotal': (l['quantity'] as int) * (l['unitPrice'] as num),
              'shortQuantity':
                  ((l['quantity'] as int) - (stock[l['productId']] ?? 0)).clamp(
                    0,
                    1 << 31,
                  ),
            },
        ];
        final response = {
          'order': {
            'id': serverId,
            'orderNumber': 'SM-2026-${serverId.toString().padLeft(6, '0')}',
            'clientRequestId': id,
            'customerId': payload['customerId'],
            'warehouseId': payload['warehouseId'],
            'orderDate': '2026-11-27T09:00:00Z',
            'status': 'Confirmed',
            'totalAmount': orderLines.fold<num>(
              0,
              (s, l) => s + (l['lineTotal']! as num),
            ),
            'lines': orderLines,
          },
          'shortLines': <Object>[],
        };
        _orders[id] = response;
        return {'id': id, 'status': 'applied', 'data': response};
      case 'location.batch':
        final points = (payload['points'] as List).length;
        locationPoints += points;
        return {
          'id': id,
          'status': 'applied',
          'data': {'accepted': points, 'duplicates': 0},
        };
      case 'visit.checkIn' || 'visit.checkOut':
        if (_visits.containsKey(id)) return {'id': id, 'status': 'duplicate'};
        _visits[id] = payload;
        return {'id': id, 'status': 'applied'};
      default:
        return {
          'id': id,
          'status': 'rejected',
          'code': 'validation',
          'message': 'unknown type ${op['type']}',
        };
    }
  }
}
