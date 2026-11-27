import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/sync/pull_applier.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/orders/presentation/cart_screen.dart';
import 'package:field_sales/features/orders/presentation/order_detail_screen.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fakes.dart';
import '../../helpers/sync_fixtures.dart';

class _IdleSync extends SyncController {
  @override
  Future<void> syncNow({bool retryFailed = false}) async {}
}

void main() {
  testWidgets('order taken offline lands in the outbox as pending', (
    tester,
  ) async {
    final db = memoryDatabase();
    await tester.runAsync(
      () => PullApplier(db).apply(
        page(
          customers: [customerJson(1)],
          products: [productJson(3)],
          stock: [
            {'productId': 3, 'warehouseId': 1, 'quantity': 1},
          ],
        ),
        now: testNow,
      ),
    );
    final router = GoRouter(
      initialLocation: '/cart',
      routes: [
        GoRoute(
          path: '/cart',
          builder: (context, state) => const CartScreen(customerId: 1),
        ),
        GoRoute(
          path: '/orders/:id',
          builder: (context, state) => OrderDetailScreen(
            localId: int.parse(state.pathParameters['id']!),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          syncControllerProvider.overrideWith(_IdleSync.new),
        ],
        child: MaterialApp.router(
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('cart.add.3')));
      await tester.pumpAndSettle();
    }
    await tester.pumpAndSettle();

    expect(find.textContaining('stok yetersiz'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cart.place')));
    await tester.pumpAndSettle();

    expect(find.text('Bekliyor'), findsOneWidget);
    expect(find.textContaining('iki kez gitmez'), findsOneWidget);
    final outbox = await tester.runAsync(
      () => db.select(db.outboxEntries).get(),
    );
    expect(outbox, hasLength(1));

    await disposeTree(tester, db);
  });
}
