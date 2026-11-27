import 'package:field_sales/core/device/device_services.dart';
import 'package:field_sales/core/sync/sync_badge.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/deliveries/data/deliveries_providers.dart';
import 'package:field_sales/features/deliveries/domain/delivery_models.dart';
import 'package:field_sales/features/deliveries/presentation/delivery_status_icon.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

class DeliveriesScreen extends ConsumerWidget {
  const DeliveriesScreen({super.key});

  Future<void> _optimise(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final stops = ref.read(todayDeliveriesProvider).value ?? const [];
    final here = await ref.read(deviceServicesProvider).currentPosition();
    final firstStop = stops
        .where((d) => d.latitude != null && d.longitude != null)
        .firstOrNull;
    final start =
        here ??
        (firstStop == null
            ? null
            : LatLng(firstStop.latitude!, firstStop.longitude!));
    if (start == null) return;
    await ref.read(deliveriesRepositoryProvider).optimiseRoute(start);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          here == null ? l10n.routeOptimisedNoGps : l10n.routeOptimised,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final stops = ref.watch(todayDeliveriesProvider).value ?? const [];
    final done = stops.where((d) => !d.isOpen).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navDeliveries),
        actions: [
          IconButton(
            key: const Key('deliveries.optimise'),
            tooltip: l10n.optimiseRoute,
            onPressed: stops.isEmpty ? null : () => _optimise(context, ref),
            icon: const Icon(Icons.alt_route),
          ),
          const SyncBadge(),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref
            .read(syncControllerProvider.notifier)
            .syncNow(retryFailed: true),
        child: ListView(
          children: [
            if (stops.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.deliveriesProgress(done, stops.length)),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: stops.isEmpty ? 0 : done / stops.length,
                    ),
                  ],
                ),
              ),
            if (stops.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l10n.noDeliveries, textAlign: TextAlign.center),
              ),
            for (final (index, d) in stops.indexed)
              ListTile(
                key: ValueKey('delivery.${d.id}'),
                leading: CircleAvatar(child: Text('${index + 1}')),
                title: Text(d.customerName),
                subtitle: Text(
                  [d.orderNumber, ?d.address, ?d.city].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: DeliveryStatusIcon(delivery: d),
                onTap: () => context.go('/deliveries/${d.id}'),
              ),
          ],
        ),
      ),
    );
  }
}
