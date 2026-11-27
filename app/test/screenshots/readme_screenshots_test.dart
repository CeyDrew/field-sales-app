@Tags(['screenshots'])
library;

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:field_sales/app.dart';
import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:field_sales/core/preferences/preferences.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/deliveries/deliveries_test.dart' show deliveryJson;
import '../flows/offline_order_flow.dart';
import '../helpers/fake_field_server.dart';
import '../helpers/fakes.dart';
import '../helpers/sync_fixtures.dart';

// README images with real fonts. Not part of the normal run:
//   flutter test test/screenshots --tags screenshots --run-skipped --update-goldens
// then build the GIF with tool/make_gif.sh.

const String _out = '../../../docs/screenshots';

class _IdleSync extends SyncController {
  @override
  Future<void> syncNow({bool retryFailed = false}) async {}
}

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT']!;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final w in ['regular', 'medium', 'bold']) {
    roboto.addFont(_bytes('$dir/roboto-$w.ttf'));
  }
  await roboto.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(_bytes('$dir/materialicons-regular.otf'))).load();
}

Future<ByteData> _bytes(String path) async =>
    ByteData.sublistView(await File(path).readAsBytes());

String _today() {
  final n = DateTime.now();
  return '${n.year}-${n.month.toString().padLeft(2, '0')}-'
      '${n.day.toString().padLeft(2, '0')}';
}

const List<(String, String, String, num)> _customers = [
  ('Kahveci Endüstri A.Ş.', 'İstanbul', 'Bağdat Cd. 214, Kadıköy', 12450.5),
  ('Anadolu Gıda Toptan', 'İstanbul', 'Halkalı Cd. 88, Küçükçekmece', 0),
  ('Ege Market Zinciri', 'İzmir', 'Mustafa Kemal Sahil Blv. 12', 48210),
  ('Başkent Kuruyemiş', 'Ankara', 'Atatürk Blv. 101, Çankaya', 3120.75),
  ('Işık Pastaneleri', 'İstanbul', 'Bahariye Cd. 5, Kadıköy', 860),
  ('Çağrı Cafe & Restoran', 'Bursa', 'Fevzi Çakmak Cd. 33', 15400),
];

const List<(String, num, int)> _products = [
  ('Filtre Kahve 1 kg', 329.9, 140),
  ('Türk Kahvesi 500 g', 189.5, 62),
  ('Espresso Çekirdek 1 kg', 459, 8),
  ('Kakao Tozu 250 g', 89.9, 0),
  ('Fındık Ezmesi 400 g', 149, 35),
  ("Bitki Çayı 20'li", 64.5, 210),
];

Future<AppDatabase> _demoDatabase(WidgetTester tester) async {
  final db = memoryDatabase();
  await tester.runAsync(() async {
    await PullApplier(db).apply({
      ...page(
        customers: [
          for (final (i, (name, city, address, balance)) in _customers.indexed)
            {
              ...customerJson(i + 1, name: name, city: city, balance: balance),
              'address': address,
            },
        ],
        products: [
          for (final (i, (name, price, _)) in _products.indexed)
            {...productJson(i + 1, price: price), 'name': name},
        ],
        stock: [
          for (final (i, (_, _, qty)) in _products.indexed)
            {'productId': i + 1, 'warehouseId': 1, 'quantity': qty},
        ],
        visits: [
          for (final (i, status) in [
            'Completed',
            'CheckedIn',
            'Planned',
            'Planned',
          ].indexed)
            {
              'id': i + 1,
              'customerId': i + 1,
              'plannedDate': _today(),
              'sequence': i + 1,
              'status': status,
              'note': i == 0 ? 'Yeni kampanya anlatıldı' : null,
            },
        ],
      ),
      'deliveries': [
        for (final (i, (name, city, address, _)) in _customers.indexed)
          {
            ...deliveryJson(
              i + 1,
              sequence: i + 1,
              status: i == 0 ? 'Delivered' : (i == 1 ? 'Failed' : 'Assigned'),
            ),
            'plannedDate': _today(),
            'customerName': name,
            'city': city,
            'address': address,
          },
      ],
    }, now: testNow);
    final orderId = await db
        .into(db.orders)
        .insert(
          OrdersCompanion.insert(
            clientRequestId: const Value('demo-1'),
            customerId: 1,
            warehouseId: 1,
            orderDate: DateTime.now().toUtc(),
            status: 'Draft',
            syncState: 'priceChanged',
            totalCents: 99470,
          ),
        );
    for (final (id, qty, price, server) in [
      (1, 2, 32990, 34990),
      (2, 1, 18950, null),
    ]) {
      await db
          .into(db.orderLines)
          .insert(
            OrderLinesCompanion.insert(
              orderLocalId: orderId,
              productId: id,
              productName: _products[id - 1].$1,
              quantity: qty,
              unitPriceCents: price,
              discountRate: 0,
              lineTotalCents: qty * price,
              serverUnitPriceCents: Value(server),
            ),
          );
    }
    await Outbox(db).enqueue(
      id: 'demo-1',
      type: 'order.create',
      payload: const {},
      now: DateTime.now(),
    );
    await Outbox(
      db,
    ).markFinal('demo-1', OutboxStatus.conflict, error: 'price_changed');
    await Outbox(db).enqueue(
      id: 'demo-2',
      type: 'visit.checkIn',
      payload: const {},
      now: DateTime.now(),
    );
  });
  return db;
}

void main() {
  setUpAll(_loadFonts);

  Future<void> shoot(String name) => expectLater(
    find.byKey(const ValueKey('screen')),
    matchesGoldenFile('$_out/$name.png'),
  );

  void phone(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(780, 1688)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.localesTestValue = const [Locale('tr')];
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearAllTestValues();
    });
  }

  Future<AppDatabase> pump(
    WidgetTester tester,
    AuthState state, {
    ThemeMode theme = ThemeMode.light,
  }) async {
    phone(tester);
    SharedPreferences.setMockInitialValues({'pref.theme': theme.name});
    final prefs = await SharedPreferences.getInstance();
    final db = await _demoDatabase(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(
            const AppConfig(flavor: AppFlavor.dev, apiBaseUrl: 'http://x'),
          ),
          sessionControllerProvider.overrideWith(
            () => FixedSessionController(state),
          ),
          appDatabaseProvider.overrideWithValue(db),
          syncControllerProvider.overrideWith(_IdleSync.new),
          onlineProvider.overrideWith((ref) => const Stream.empty()),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const RepaintBoundary(
          key: ValueKey('screen'),
          child: FieldSalesApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return db;
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('sales rep screens', (tester) async {
    final db = await pump(tester, const SignedIn(testUser));
    await shoot('today');

    await tapAndSettle(tester, find.byIcon(Icons.store_outlined));
    await shoot('customers');

    await tapAndSettle(tester, find.text('Kahveci Endüstri A.Ş.'));
    await shoot('customer-detail');

    await tapAndSettle(tester, find.byIcon(Icons.receipt_long_outlined));
    await tapAndSettle(tester, find.byKey(const ValueKey('order.1')));
    await shoot('price-conflict');

    await tapAndSettle(tester, find.byIcon(Icons.inventory_2_outlined));
    await shoot('catalog');

    await tapAndSettle(tester, find.byIcon(Icons.sync));
    await shoot('sync');
    await disposeTree(tester, db);
  });

  testWidgets('driver screens', (tester) async {
    final db = await pump(tester, const SignedIn(testDriver));
    await shoot('deliveries');

    await tapAndSettle(tester, find.text('Ege Market Zinciri'));
    await shoot('delivery-detail');
    await disposeTree(tester, db);
  });

  testWidgets('dark theme and login', (tester) async {
    var db = await pump(
      tester,
      const SignedIn(testUser),
      theme: ThemeMode.dark,
    );
    await shoot('today-dark');
    await disposeTree(tester, db);

    db = await pump(tester, const SignedOut());
    await shoot('login');
    await disposeTree(tester, db);
  });

  testWidgets('airplane mode order, frames for the GIF', (tester) async {
    phone(tester);
    final server = FakeFieldServer()
      ..productNames.addAll({3: 'Filtre Kahve 1 kg', 4: 'Kakao Tozu 250 g'})
      ..prices.addAll({3: 329.9, 4: 89.9})
      ..customers.addAll([
        for (final (i, (name, city, address, balance))
            in _customers.skip(1).indexed)
          {
            ...customerJson(i + 2, name: name, city: city, balance: balance),
            'address': address,
          },
      ]);
    await offlineOrderFlow(
      tester,
      server: server,
      capture: (step) => shoot('gif/$step'),
    );
  });
}
