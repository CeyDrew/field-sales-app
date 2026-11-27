import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:field_sales/app.dart';
import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/device/device_services.dart';
import 'package:field_sales/core/network/network_providers.dart';
import 'package:field_sales/core/storage/secure_store.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/auth/data/auth_api.dart';
import 'package:field_sales/features/auth/data/pin_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../helpers/fake_field_server.dart';

class _NoDevice extends DeviceServices {
  const _NoDevice();

  @override
  Future<LatLng?> currentPosition() async => null;
}

/// The README demo as a test: sign in, take an order in airplane mode, come
/// back online, and the order reaches the server exactly once.
///
/// Shared by the widget test (runs on any host) and the integration test
/// (runs on an Android emulator in CI). Only the server is fake.
///
/// [capture] is called at each demo step (the README GIF is built from it);
/// [server] lets the caller dress the fake server with demo data.
Future<void> offlineOrderFlow(
  WidgetTester tester, {
  Future<void> Function(String step)? capture,
  FakeFieldServer? server,
}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  server ??= FakeFieldServer();
  Future<void> shot(String step) async => capture?.call(step);
  final online = StreamController<bool>.broadcast();
  final db = AppDatabase(NativeDatabase.memory());
  final storage = MemorySecureStore();

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
    }
  }

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(flavor: AppFlavor.dev, apiBaseUrl: 'http://fake'),
        ),
        secureStoreProvider.overrideWithValue(storage),
        appDatabaseProvider.overrideWithValue(db),
        authApiProvider.overrideWithValue(AuthApi(server.client())),
        apiClientProvider.overrideWithValue(server.client()),
        pinStoreProvider.overrideWith(
          (ref) => PinStore(storage, iterations: 10),
        ),
        onlineProvider.overrideWith((ref) => online.stream),
        deviceServicesProvider.overrideWithValue(const _NoDevice()),
      ],
      child: const RepaintBoundary(
        key: ValueKey('screen'),
        child: FieldSalesApp(),
      ),
    ),
  );
  await settle();

  // Sign in with the demo account and set a PIN.
  await tester.tap(find.text('temsilci@erp.local'));
  await tester.tap(find.byKey(const Key('login.submit')));
  await settle();
  for (var i = 0; i < 2; i++) {
    await tester.enterText(find.byKey(const Key('pin.input')), '1234');
    await settle();
  }
  expect(find.textContaining('Merhaba'), findsOneWidget);

  // First sync brought the customer list.
  await tester.tap(find.text('Müşteriler'));
  await settle();
  expect(find.text('Kahveci Endüstri'), findsOneWidget);
  await shot('1_online');

  // Airplane mode: the order is taken and saved locally.
  server.online = false;
  online.add(false);
  await settle();
  await shot('2_offline');
  await tester.tap(find.text('Kahveci Endüstri'));
  await settle();
  await tester.tap(find.byKey(const Key('customer.newOrder')));
  await settle();
  await tester.tap(find.byKey(const ValueKey('cart.add.3')));
  await settle();
  await tester.tap(find.byKey(const ValueKey('cart.add.3')));
  await settle();
  await shot('3_cart');
  await tester.tap(find.byKey(const Key('cart.place')));
  await settle();
  expect(find.text('Bekliyor'), findsOneWidget);
  expect(server.orders, isEmpty);
  await shot('4_pending');

  // Connection back: the trigger syncs and the order goes out once.
  server.online = true;
  online.add(true);
  await settle();

  expect(server.orders, hasLength(1));
  expect(find.text('SM-2026-000900'), findsOneWidget);
  expect(find.text('Onaylandı'), findsOneWidget);
  await shot('5_confirmed');

  await tester.pumpWidget(const SizedBox());
  await tester.pump(Duration.zero);
  await tester.runAsync(db.close);
  await online.close();
}
