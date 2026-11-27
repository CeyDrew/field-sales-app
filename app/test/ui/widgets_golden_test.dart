import 'package:alchemist/alchemist.dart';
import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/theme/app_theme.dart';
import 'package:field_sales/core/util/search.dart';
import 'package:field_sales/features/auth/domain/auth_state.dart';
import 'package:field_sales/features/auth/presentation/login_screen.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/features/catalog/presentation/catalog_screen.dart';
import 'package:field_sales/features/deliveries/presentation/delivery_status_icon.dart';
import 'package:field_sales/features/orders/presentation/order_status_chip.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../helpers/fakes.dart';

Widget _localized(Widget child, {ThemeData? theme}) => Localizations(
  locale: const Locale('tr'),
  delegates: AppLocalizations.localizationsDelegates,
  child: Theme(
    data: theme ?? AppTheme.light(),
    child: Material(child: child),
  ),
);

Order _order(String syncState, String status) => Order(
  localId: 1,
  customerId: 1,
  warehouseId: 1,
  orderDate: testNow,
  status: status,
  syncState: syncState,
  totalCents: 0,
);

Delivery _delivery(String status) => Delivery(
  id: 1,
  orderId: 1,
  orderNumber: 'SP-1',
  plannedDate: '2026-11-27',
  sequence: 1,
  status: status,
  customerName: 'X',
  itemsJson: '[]',
  hasProof: false,
);

void main() {
  // goldenTest registers tests and returns a Future that completes at once.
  // ignore_for_file: discarded_futures
  for (final (name, theme) in [
    ('light', AppTheme.light()),
    ('dark', AppTheme.dark()),
  ]) {
    goldenTest(
      'order and delivery states ($name)',
      fileName: 'status_badges_$name',
      builder: () => GoldenTestGroup(
        columns: 3,
        children: [
          for (final (label, sync, status) in [
            ('pending', 'pending', 'Draft'),
            ('price changed', 'priceChanged', 'Draft'),
            ('rejected', 'rejected', 'Draft'),
            ('confirmed', 'synced', 'Confirmed'),
            ('shipped', 'synced', 'Shipped'),
            ('delivered', 'synced', 'Delivered'),
          ])
            GoldenTestScenario(
              name: label,
              child: _localized(
                OrderStatusChip(order: _order(sync, status)),
                theme: theme,
              ),
            ),
          for (final status in ['Assigned', 'Delivered', 'Failed'])
            GoldenTestScenario(
              name: 'delivery $status',
              child: _localized(
                DeliveryStatusIcon(delivery: _delivery(status)),
                theme: theme,
              ),
            ),
        ],
      ),
    );
  }

  goldenTest(
    'product tile with and without stock',
    fileName: 'product_tile',
    constraints: const BoxConstraints(maxWidth: 400),
    builder: () => GoldenTestGroup(
      columns: 1,
      children: [
        for (final stock in [42, 0])
          GoldenTestScenario(
            name: 'stock $stock',
            child: _localized(
              SizedBox(
                width: 380,
                child: ProductTile(
                  product: Product(
                    id: 3,
                    sku: 'SKU-0003',
                    name: 'Filtre Kahve 1 kg',
                    searchKey: searchKey(['Filtre Kahve']),
                    category: 'Gıda',
                    unit: 'Paket',
                    unitPriceCents: 32990,
                    isActive: true,
                  ),
                  stock: stock,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  goldenTest(
    'login screen after the session expired',
    fileName: 'login_expired',
    constraints: const BoxConstraints.tightFor(width: 390, height: 844),
    builder: () => ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(flavor: AppFlavor.dev, apiBaseUrl: 'http://x'),
        ),
        sessionControllerProvider.overrideWith(
          () => FixedSessionController(const SignedOut(expired: true)),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        debugShowCheckedModeBanner: false,
        home: const LoginScreen(),
      ),
    ),
  );
}
