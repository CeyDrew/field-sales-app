import 'dart:async';
import 'dart:io';

import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/location/location_pings.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'location_tracker.g.dart';

enum TrackingState { off, on, denied }

/// Source of position fixes; replaced in tests.
typedef FixStream = Stream<Fix> Function();

Stream<Fix> _geolocatorFixes() {
  final settings = switch (defaultTargetPlatform) {
    // A foreground service with a visible notification: Android keeps it
    // alive under Doze, and the user always sees that tracking is on.
    TargetPlatform.android => AndroidSettings(
      distanceFilter: 50,
      intervalDuration: const Duration(minutes: 1),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Saha Satış',
        notificationText: 'Mesai boyunca konum kaydediliyor',
        enableWakeLock: true,
      ),
    ),
    TargetPlatform.iOS => AppleSettings(
      distanceFilter: 50,
      activityType: ActivityType.automotiveNavigation,
      pauseLocationUpdatesAutomatically: true,
      showBackgroundLocationIndicator: true,
    ),
    _ => const LocationSettings(distanceFilter: 50),
  };
  return Geolocator.getPositionStream(locationSettings: settings).map(
    (p) => (
      position: LatLng(p.latitude, p.longitude),
      at: p.timestamp,
      accuracy: p.accuracy,
    ),
  );
}

@Riverpod(keepAlive: true)
FixStream fixStream(Ref ref) => _geolocatorFixes;

@Riverpod(keepAlive: true)
Future<bool> Function() locationPermission(Ref ref) => () async {
  if (!(Platform.isAndroid || Platform.isIOS)) return false;
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  return permission == LocationPermission.always ||
      permission == LocationPermission.whileInUse;
};

/// Location only while the shift is on. Denied permission is not an error:
/// the app keeps working without location.
@Riverpod(keepAlive: true)
class LocationTracker extends _$LocationTracker {
  StreamSubscription<Fix>? _sub;
  Fix? _last;

  @override
  TrackingState build() {
    ref.onDispose(() => _sub?.cancel());
    return TrackingState.off;
  }

  Fix? get lastFix => _last;

  Future<void> start() async {
    if (state == TrackingState.on) return;
    if (!await ref.read(locationPermissionProvider)()) {
      state = TrackingState.denied;
      return;
    }
    final store = LocationPingStore(ref.read(appDatabaseProvider));
    _sub = ref.read(fixStreamProvider)().listen((fix) async {
      if (!shouldRecord(_last, fix)) return;
      _last = fix;
      await store.record(fix);
    }, onError: (Object _) => state = TrackingState.off);
    state = TrackingState.on;
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    state = TrackingState.off;
  }
}
