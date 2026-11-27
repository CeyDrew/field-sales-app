import 'package:field_sales/app.dart';
import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

Future<void> pumpApp(WidgetTester tester, AuthState state) async {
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
      ],
      child: const FieldSalesApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('signed-in user lands on today and can switch tabs', (
    tester,
  ) async {
    await pumpApp(tester, const SignedIn(testUser));

    expect(find.text('Merhaba, Ayşe Demir'), findsOneWidget);

    await tester.tap(find.text('Müşteriler'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Müşteriler'), findsOneWidget);
  });

  testWidgets('signed-out user sees the login form with demo accounts', (
    tester,
  ) async {
    await pumpApp(tester, const SignedOut(expired: true));

    expect(find.byKey(const Key('login.submit')), findsOneWidget);
    expect(find.textContaining('Oturumunuz sona erdi'), findsOneWidget);
    expect(find.text('temsilci@erp.local'), findsOneWidget);
  });

  testWidgets('locked session shows the PIN screen', (tester) async {
    await pumpApp(tester, const Locked(testUser));

    expect(find.byKey(const Key('pin.input')), findsOneWidget);
    expect(find.textContaining('Ayşe Demir'), findsOneWidget);
  });
}
