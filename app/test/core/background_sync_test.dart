import 'package:field_sales/core/background/background_sync.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/deeplink/deep_links.dart';
import 'package:field_sales/core/network/network_providers.dart';
import 'package:field_sales/core/notifications/sync_notifications.dart';
import 'package:field_sales/core/storage/secure_store.dart';
import 'package:field_sales/core/sync/sync_api.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/core/util/search.dart';
import 'package:field_sales/features/auth/data/session_store.dart';
import 'package:field_sales/features/orders/data/orders_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_field_server.dart';
import '../helpers/fakes.dart';
import '../helpers/sync_fixtures.dart';

class _RecordingNotifications extends SyncNotifications {
  final List<SyncSummary> shown = [];

  @override
  Future<void> init({void Function(String route)? onTap}) async {}

  @override
  Future<void> show(SyncSummary summary) async => shown.add(summary);
}

void main() {
  group('deep links', () {
    test('custom scheme host becomes the first path segment', () {
      expect(
        routeForDeepLink(Uri.parse('fieldsales://orders/123')),
        '/orders/123',
      );
      expect(
        routeForDeepLink(Uri.parse('fieldsales://deliveries/7/proof')),
        '/deliveries/7/proof',
      );
      expect(
        routeForDeepLink(Uri.parse('https://example.com/orders/1')),
        isNull,
      );
    });
  });

  group('background sync', () {
    late AppDatabase db;
    late MemorySecureStore storage;
    late FakeFieldServer server;
    late _RecordingNotifications notifications;

    ProviderContainer container() {
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          secureStoreProvider.overrideWithValue(storage),
          syncApiProvider.overrideWithValue(SyncApi(server.client())),
          apiClientProvider.overrideWithValue(server.client()),
          clockProvider.overrideWithValue(() => testNow),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    setUp(() {
      db = memoryDatabase();
      storage = MemorySecureStore();
      server = FakeFieldServer();
      notifications = _RecordingNotifications();
    });
    tearDown(() => db.close());

    test('without a stored session it does nothing', () async {
      expect(await runBackgroundSync(container(), notifications), isTrue);
      expect(server.received, isEmpty);
    });

    test(
      'sends pending orders and notifies with a link to the order',
      () async {
        await SessionStore(storage).save(session('a'));
        final localId = await OrdersRepository(db, clock: () => testNow).place(
          customerId: 1,
          warehouseId: 1,
          lines: [
            (
              product: Product(
                id: 3,
                sku: 'SKU-3',
                name: 'Ürün 3',
                searchKey: searchKey(['Ürün 3']),
                category: '',
                unit: 'Adet',
                unitPriceCents: 12990,
                isActive: true,
              ),
              quantity: 2,
            ),
          ],
        );

        expect(await runBackgroundSync(container(), notifications), isTrue);

        final [summary] = notifications.shown;
        expect(summary.confirmed, hasLength(1));
        expect(summary.body, '1 sipariş onaylandı');
        expect(summary.route, '/orders/$localId');
      },
    );

    test('a price change asks for attention', () async {
      await SessionStore(storage).save(session('a'));
      server.prices[3] = 150;
      await OrdersRepository(db, clock: () => testNow).place(
        customerId: 1,
        warehouseId: 1,
        lines: [
          (
            product: const Product(
              id: 3,
              sku: 'SKU-3',
              name: 'Ürün 3',
              searchKey: '',
              category: '',
              unit: 'Adet',
              unitPriceCents: 12990,
              isActive: true,
            ),
            quantity: 1,
          ),
        ],
      );

      await runBackgroundSync(container(), notifications);

      expect(
        notifications.shown.single.title,
        'Siparişlerde onayınız gerekiyor',
      );
    });
  });
}
