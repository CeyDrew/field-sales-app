import 'package:field_sales/app.dart';
import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';
import 'helpers/sync_fixtures.dart';

class _IdleSync extends SyncController {
  @override
  Future<void> syncNow({bool retryFailed = false}) async {}
}

Future<AppDatabase> pumpApp(WidgetTester tester, AuthState state) async {
  final db = memoryDatabase();
  tester.platformDispatcher.localesTestValue = const [Locale('tr')];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(
            flavor: AppFlavor.dev,
            apiBaseUrl: 'http://localhost',
          ),
        ),
        sessionControllerProvider.overrideWith(
          () => FixedSessionController(state),
        ),
        appDatabaseProvider.overrideWithValue(db),
        syncControllerProvider.overrideWith(_IdleSync.new),
        onlineProvider.overrideWith((ref) => const Stream.empty()),
      ],
      child: const FieldSalesApp(),
    ),
  );
  await tester.pumpAndSettle();
  return db;
}

void main() {
  testWidgets('signed-in user lands on today and can switch tabs', (
    tester,
  ) async {
    final db = await pumpApp(tester, const SignedIn(testUser));

    expect(find.text('Merhaba, Ayşe Demir'), findsOneWidget);

    await tester.tap(find.text('Müşteriler'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Müşteriler'), findsOneWidget);
    expect(find.textContaining('Henüz veri yok'), findsOneWidget);
    await disposeTree(tester, db);
  });

  testWidgets('signed-out user sees the login form with demo accounts', (
    tester,
  ) async {
    final db = await pumpApp(tester, const SignedOut(expired: true));

    expect(find.byKey(const Key('login.submit')), findsOneWidget);
    expect(find.textContaining('Oturumunuz sona erdi'), findsOneWidget);
    expect(find.text('temsilci@erp.local'), findsOneWidget);
    await disposeTree(tester, db);
  });

  testWidgets('locked session shows the PIN screen', (tester) async {
    final db = await pumpApp(tester, const Locked(testUser));

    expect(find.byKey(const Key('pin.input')), findsOneWidget);
    expect(find.textContaining('Ayşe Demir'), findsOneWidget);
    await disposeTree(tester, db);
  });
}
