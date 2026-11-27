import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/features/orders/domain/order_sync_state.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// What a background sync changed for the device's own orders.
final class SyncSummary {
  const SyncSummary({
    this.confirmed = const [],
    this.conflicts = const [],
    this.rejected = const [],
  });

  final List<Order> confirmed;
  final List<Order> conflicts;
  final List<Order> rejected;

  bool get isEmpty =>
      confirmed.isEmpty && conflicts.isEmpty && rejected.isEmpty;

  /// Where a tap should go: the single affected order, or the orders list.
  String get route {
    final all = [...conflicts, ...rejected, ...confirmed];
    return all.length == 1 ? '/orders/${all.single.localId}' : '/orders';
  }

  String get title => conflicts.isNotEmpty || rejected.isNotEmpty
      ? 'Siparişlerde onayınız gerekiyor'
      : 'Siparişler gönderildi';

  String get body => [
    if (confirmed.isNotEmpty) '${confirmed.length} sipariş onaylandı',
    if (conflicts.isNotEmpty) '${conflicts.length} siparişte fiyat değişti',
    if (rejected.isNotEmpty) '${rejected.length} sipariş reddedildi',
  ].join(' · ');
}

/// Pending orders before a sync, to compare with afterwards.
Future<Set<int>> pendingOrderIds(AppDatabase db) async {
  final rows = await (db.select(
    db.orders,
  )..where((o) => o.syncState.equals(OrderSyncState.pending.name))).get();
  return rows.map((o) => o.localId).toSet();
}

Future<SyncSummary> summarise(AppDatabase db, Set<int> pendingBefore) async {
  if (pendingBefore.isEmpty) return const SyncSummary();
  final rows = await (db.select(
    db.orders,
  )..where((o) => o.localId.isIn(pendingBefore))).get();
  List<Order> inState(OrderSyncState s) =>
      rows.where((o) => o.syncState == s.name).toList();
  return SyncSummary(
    confirmed: inState(OrderSyncState.synced),
    conflicts: inState(OrderSyncState.priceChanged),
    rejected: inState(OrderSyncState.rejected),
  );
}

/// Local notifications; no push service or Firebase project needed.
class SyncNotifications {
  SyncNotifications([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const _channel = AndroidNotificationDetails(
    'sync',
    'Senkron',
    channelDescription: 'Arka planda gönderilen siparişlerin sonucu',
  );

  final FlutterLocalNotificationsPlugin _plugin;

  Future<void> init({void Function(String route)? onTap}) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload case final route?) onTap?.call(route);
      },
    );
  }

  /// Route of the notification that cold-started the app, if any.
  Future<String?> launchRoute() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    return (details?.didNotificationLaunchApp ?? false)
        ? details!.notificationResponse?.payload
        : null;
  }

  Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  Future<void> show(SyncSummary summary) => _plugin.show(
    id: 1,
    title: summary.title,
    body: summary.body,
    payload: summary.route,
    notificationDetails: const NotificationDetails(
      android: _channel,
      iOS: DarwinNotificationDetails(),
    ),
  );
}
