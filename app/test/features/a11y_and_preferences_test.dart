import 'package:field_sales/app.dart';
import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/preferences/preferences.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/sync_fixtures.dart';

class _IdleSync extends SyncController {
  @override
  Future<void> syncNow({bool retryFailed = false}) async {}
}

Future<AppDatabase> _pumpApp(
  WidgetTester tester,
  AuthState state, {
  SharedPreferences? prefs,
  double textScale = 1,
}) async {
  tester.platformDispatcher.localesTestValue = const [Locale('tr')];
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final db = memoryDatabase();
  await tester.runAsync(
    () => PullApplier(db).apply(
      page(
        customers: [
          customerJson(
            1,
            name: 'Çok Uzun Adlı Toptan Gıda Pazarlama Ltd. Şti.',
          ),
        ],
      ),
      now: testNow,
    ),
  );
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
      child: const FieldSalesApp(),
    ),
  );
  await tester.pumpAndSettle();
  return db;
}

void main() {
  testWidgets('login screen meets tap target, label and contrast guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final db = await _pumpApp(tester, const SignedOut());

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));

    await disposeTree(tester, db);
    handle.dispose();
  });

  testWidgets('today and customers survive 2x text without overflow', (
    tester,
  ) async {
    final db = await _pumpApp(tester, const SignedIn(testUser), textScale: 2);

    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.store_outlined));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Çok Uzun Adlı'), findsOneWidget);

    await disposeTree(tester, db);
  });

  testWidgets('theme and language choices apply at once and persist', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = await _pumpApp(tester, const SignedIn(testUser), prefs: prefs);

    await tester.tap(find.byKey(const Key('today.menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ayarlar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Koyu'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
      Brightness.dark,
    );

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);

    expect(prefs.getString('pref.theme'), 'dark');
    expect(prefs.getString('pref.locale'), 'en');

    await disposeTree(tester, db);
  });
}
