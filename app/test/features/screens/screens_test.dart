import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/network/safe_log_interceptor.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/features/catalog/presentation/catalog_screen.dart';
import 'package:field_sales/features/home/presentation/settings_screen.dart';
import 'package:field_sales/features/orders/presentation/order_detail_screen.dart';
import 'package:field_sales/features/orders/presentation/orders_screen.dart';
import 'package:field_sales/features/sync/presentation/sync_screen.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';
import '../../helpers/sync_fixtures.dart';

class _IdleSync extends SyncController {
  @override
  Future<void> syncNow({bool retryFailed = false}) async {}
}

Future<AppDatabase> _seeded(WidgetTester tester) async {
  final db = memoryDatabase();
  await tester.runAsync(() async {
    await PullApplier(db).apply(
      page(
        customers: [customerJson(1)],
        products: [productJson(3), productJson(4, price: 10)],
        stock: [
          {'productId': 3, 'warehouseId': 1, 'quantity': 12},
        ],
      ),
      now: testNow,
    );
    final localId = await db
        .into(db.orders)
        .insert(
          OrdersCompanion.insert(
            clientRequestId: const Value('key-1'),
            customerId: 1,
            warehouseId: 1,
            orderDate: testNow,
            status: 'Draft',
            syncState: 'priceChanged',
            totalCents: 12990,
          ),
        );
    await db
        .into(db.orderLines)
        .insert(
          OrderLinesCompanion.insert(
            orderLocalId: localId,
            productId: 3,
            productName: 'Ürün 3',
            quantity: 1,
            unitPriceCents: 12990,
            discountRate: 0,
            lineTotalCents: 12990,
            serverUnitPriceCents: const Value(14990),
          ),
        );
    await Outbox(db).enqueue(
      id: 'key-1',
      type: 'order.create',
      payload: const {'customerId': 1, 'warehouseId': 1, 'lines': <Object>[]},
      now: testNow,
    );
    await Outbox(
      db,
    ).markFinal('key-1', OutboxStatus.conflict, error: 'price_changed');
  });
  return db;
}

Future<void> _pump(WidgetTester tester, AppDatabase db, Widget screen) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          syncControllerProvider.overrideWith(_IdleSync.new),
          appConfigProvider.overrideWithValue(
            const AppConfig(flavor: AppFlavor.dev, apiBaseUrl: 'http://x'),
          ),
          sessionControllerProvider.overrideWith(
            () => FixedSessionController(const SignedIn(testUser)),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: screen,
        ),
      ),
    );

void main() {
  testWidgets('price conflict shows old and new price and can be accepted', (
    tester,
  ) async {
    final db = await _seeded(tester);
    await _pump(tester, db, const OrderDetailScreen(localId: 1));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('order.conflict')), findsOneWidget);
    expect(find.textContaining('₺129,90', findRichText: true), findsWidgets);
    expect(find.textContaining('₺149,90', findRichText: true), findsWidgets);

    await tester.tap(find.byKey(const Key('order.conflict.accept')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('order.conflict')), findsNothing);
    expect(find.text('Bekliyor'), findsOneWidget);
    await disposeTree(tester, db);
  });

  testWidgets('orders list filters problem orders', (tester) async {
    final db = await _seeded(tester);
    await _pump(tester, db, const OrdersScreen());
    await tester.pumpAndSettle();

    expect(find.text('Fiyat değişti'), findsOneWidget);
    await tester.tap(find.text('Bekleyen'));
    await tester.pumpAndSettle();
    expect(find.text('Sonuç yok.'), findsOneWidget);
    await tester.tap(find.text('Sorunlu'));
    await tester.pumpAndSettle();
    expect(find.text('Fiyat değişti'), findsOneWidget);
    await disposeTree(tester, db);
  });

  testWidgets('sync screen lists the outbox and syncs on demand', (
    tester,
  ) async {
    final db = await _seeded(tester);
    await _pump(tester, db, const SyncScreen());
    await tester.pumpAndSettle();

    expect(find.text('Bekleyen işlemler (1)'), findsOneWidget);
    expect(find.text('Sipariş'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sync.now')));
    await tester.pumpAndSettle();
    await disposeTree(tester, db);
  });

  testWidgets('catalog shows stock and the per-warehouse sheet', (
    tester,
  ) async {
    final db = await _seeded(tester);
    await _pump(tester, db, const CatalogScreen());
    await tester.pumpAndSettle();

    expect(find.text('12 Adet'), findsOneWidget);
    expect(find.text('0 Adet'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '8690000000004');
    await tester.pumpAndSettle();
    expect(find.text('Ürün 3'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ürün 3'));
    await tester.pumpAndSettle();
    expect(find.text('İstanbul Depo'), findsOneWidget);
    await disposeTree(tester, db);
  });

  testWidgets('settings warns before signing out with unsent work', (
    tester,
  ) async {
    final db = await _seeded(tester);
    await _pump(tester, db, const SettingsScreen());
    await tester.pumpAndSettle();

    expect(find.text('temsilci@erp.local'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings.logout')));
    await tester.pumpAndSettle();
    expect(find.textContaining('henüz gönderilmedi'), findsOneWidget);
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    await disposeTree(tester, db);
  });

  test('HTTP log has method, path and status but never bodies', () async {
    final lines = <String>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://fake'))
      ..httpClientAdapter = FakeAdapter(
        (o) async => const FakeResponse(200, {'secret': 'token'}),
      )
      ..interceptors.add(SafeLogInterceptor(sink: lines.add));

    await dio.post<void>(
      '/api/v1/auth/login?email=a@b.c',
      data: {'password': 'Demo123!'},
    );

    expect(lines.single, startsWith('[http] POST /api/v1/auth/login -> 200'));
    expect(lines.single, isNot(contains('Demo123')));
    expect(lines.single, isNot(contains('a@b.c')));
  });
}
