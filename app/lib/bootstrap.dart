import 'dart:async';
import 'dart:io';

import 'package:field_sales/app.dart';
import 'package:field_sales/core/background/background_sync.dart';
import 'package:field_sales/core/config/app_config.dart';
import 'package:field_sales/core/deeplink/deep_links.dart';
import 'package:field_sales/core/notifications/sync_notifications.dart';
import 'package:field_sales/core/preferences/preferences.dart';
import 'package:field_sales/core/router/app_router.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> bootstrap(AppConfig config) async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(config),
      sharedPreferencesProvider.overrideWithValue(prefs),
    ],
  );
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const FieldSalesApp(),
    ),
  );
  await _connectPlatform(container);
}

/// Notification taps, deep links and the periodic background sync. Kept out
/// of the widget tree so widget tests never touch these plugins.
Future<void> _connectPlatform(ProviderContainer container) async {
  if (!(Platform.isAndroid || Platform.isIOS)) return;
  final router = container.read(routerProvider);

  listenForDeepLinks(router);

  final notifications = SyncNotifications();
  await notifications.init(onTap: router.go);
  if (await notifications.launchRoute() case final route?) router.go(route);
  unawaited(notifications.requestPermission());

  // iOS has no periodic WorkManager equivalent without BGTaskScheduler
  // registration; the iOS build is a compile check only, so Android only.
  if (Platform.isAndroid) await registerBackgroundSync();
}
