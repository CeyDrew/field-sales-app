import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/features/customers/presentation/customers_screen.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';
import '../../helpers/sync_fixtures.dart';

void main() {
  testWidgets('lists local customers and searches Turkish-insensitively', (
    tester,
  ) async {
    final db = memoryDatabase();
    await tester.runAsync(
      () => PullApplier(db).apply(
        page(
          customers: [
            customerJson(1, name: 'Işık Gıda', city: 'Ankara'),
            customerJson(2, name: 'Deniz Market'),
          ],
        ),
        now: testNow,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(
          locale: Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CustomersScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Işık Gıda'), findsOneWidget);
    expect(find.text('Deniz Market'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'isik');
    await tester.pumpAndSettle();

    expect(find.text('Işık Gıda'), findsOneWidget);
    expect(find.text('Deniz Market'), findsNothing);

    await disposeTree(tester, db);
  });
}
