import 'package:field_sales/app.dart';
import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';
import '../../helpers/sync_fixtures.dart';
import 'deliveries_test.dart' show deliveryJson;

class _IdleSync extends SyncController {
  @override
  Future<void> syncNow({bool retryFailed = false}) async {}
}

void main() {
  testWidgets('driver records a failed delivery offline', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('tr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final db = memoryDatabase();
    await tester.runAsync(
      () => PullApplier(db).apply({
        ...page(),
        'deliveries': [deliveryJson(1), deliveryJson(2, sequence: 2)],
      }, now: testNow),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(
            const AppConfig(flavor: AppFlavor.dev, apiBaseUrl: 'http://x'),
          ),
          sessionControllerProvider.overrideWith(
            () => FixedSessionController(const SignedIn(testDriver)),
          ),
          appDatabaseProvider.overrideWithValue(db),
          syncControllerProvider.overrideWith(_IdleSync.new),
          onlineProvider.overrideWith((ref) => const Stream.empty()),
        ],
        child: const FieldSalesApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Driver lands on deliveries; no sales tabs.
    expect(find.text('Müşteriler'), findsNothing);
    expect(find.text('0/2 teslimat tamamlandı'), findsOneWidget);

    await tester.tap(find.text('Müşteri 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delivery.fail')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reason.CustomerAbsent')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fail.submit')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Müşteri yerinde yok'), findsOneWidget);
    final outbox = await tester.runAsync(
      () => db.select(db.outboxEntries).get(),
    );
    expect(outbox!.single.type, 'delivery.fail');

    await disposeTree(tester, db);
  });
}
