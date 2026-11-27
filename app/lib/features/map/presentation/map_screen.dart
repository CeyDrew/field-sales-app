import 'package:field_sales/core/location/location_tracker.dart';
import 'package:field_sales/core/sync/sync_badge.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/features/deliveries/data/deliveries_providers.dart';
import 'package:field_sales/features/deliveries/domain/delivery_models.dart';
import 'package:field_sales/features/visits/data/visits_repository.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

typedef MapStop = ({
  int order,
  LatLng position,
  String title,
  bool done,
  String route,
});

/// Today's stops on OpenStreetMap. Markers come from the local database, so
/// they show offline; only the tiles need a connection.
class MapScreen extends ConsumerWidget {
  const MapScreen({super.key});

  static const _fallbackCenter = LatLng(41.0082, 28.9784);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDriver =
        ref.watch(sessionControllerProvider).value?.user?.isDriver ?? false;
    final stops = isDriver ? _deliveryStops(ref) : _visitStops(ref);
    ref.watch(locationTrackerProvider);
    final me = ref.read(locationTrackerProvider.notifier).lastFix?.position;
    final scheme = Theme.of(context).colorScheme;

    final points = [for (final s in stops) s.position, ?me];
    final options = points.length >= 2
        ? MapOptions(
            initialCameraFit: CameraFit.coordinates(
              coordinates: points,
              padding: const EdgeInsets.all(48),
            ),
          )
        : MapOptions(
            initialCenter: points.firstOrNull ?? _fallbackCenter,
            initialZoom: 12,
          );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navMap), actions: const [SyncBadge()]),
      body: FlutterMap(
        options: options,
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'dev.ceydrew.field_sales',
          ),
          if (stops.length >= 2)
            PolylineLayer(
              polylines: [
                Polyline(
                  points: [for (final s in stops) s.position],
                  strokeWidth: 3,
                  color: scheme.primary.withValues(alpha: 0.6),
                ),
              ],
            ),
          MarkerLayer(
            markers: [
              for (final s in stops)
                Marker(
                  point: s.position,
                  width: 40,
                  height: 40,
                  child: GestureDetector(
                    onTap: () => context.go(s.route),
                    child: Tooltip(
                      message: s.title,
                      child: CircleAvatar(
                        backgroundColor: s.done
                            ? scheme.surfaceContainerHighest
                            : scheme.primary,
                        foregroundColor: s.done
                            ? scheme.onSurfaceVariant
                            : scheme.onPrimary,
                        child: Text('${s.order}'),
                      ),
                    ),
                  ),
                ),
              if (me != null)
                Marker(
                  point: me,
                  width: 24,
                  height: 24,
                  child: Icon(
                    Icons.my_location,
                    color: scheme.tertiary,
                    semanticLabel: l10n.myLocation,
                  ),
                ),
            ],
          ),
          const RichAttributionWidget(
            attributions: [TextSourceAttribution('OpenStreetMap contributors')],
          ),
        ],
      ),
    );
  }

  List<MapStop> _deliveryStops(WidgetRef ref) => [
    for (final (i, d)
        in (ref.watch(todayDeliveriesProvider).value ?? const []).indexed)
      if (d.latitude != null && d.longitude != null)
        (
          order: i + 1,
          position: LatLng(d.latitude!, d.longitude!),
          title: d.customerName,
          done: !d.isOpen,
          route: '/deliveries/${d.id}',
        ),
  ];

  List<MapStop> _visitStops(WidgetRef ref) => [
    for (final (i, (:visit, :customer))
        in (ref.watch(todayVisitsProvider).value ?? const []).indexed)
      if (customer?.latitude != null && customer?.longitude != null)
        (
          order: i + 1,
          position: LatLng(customer!.latitude!, customer.longitude!),
          title: customer.name,
          done: visit.status == 'Completed',
          route: '/customers/${customer.id}',
        ),
  ];
}
