import 'dart:async';

import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/device/device_services.dart';
import 'package:field_sales/core/location/location_tracker.dart';
import 'package:field_sales/core/sync/sync_badge.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/auth/presentation/session_controller.dart';
import 'package:field_sales/features/deliveries/data/deliveries_providers.dart';
import 'package:field_sales/features/deliveries/domain/delivery_models.dart';
import 'package:field_sales/features/orders/data/orders_providers.dart';
import 'package:field_sales/features/visits/data/visits_repository.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(sessionControllerProvider).value?.user;
    final unsent = ref.watch(unsentCountProvider).value ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navToday),
        actions: [
          const SyncBadge(),
          PopupMenuButton<String>(
            key: const Key('today.menu'),
            onSelected: (value) => switch (value) {
              'lock' => ref.read(sessionControllerProvider.notifier).lock(),
              'settings' => context.go('/today/settings'),
              _ => null,
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'settings', child: Text(l10n.settings)),
              PopupMenuItem(value: 'lock', child: Text(l10n.lockNow)),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref
            .read(syncControllerProvider.notifier)
            .syncNow(retryFailed: true),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                l10n.todayGreeting(user?.fullName ?? ''),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                DateFormat.yMMMMEEEEd(l10n.localeName).format(DateTime.now()),
              ),
            ),
            const _ShiftCard(),
            if (unsent > 0)
              ListTile(
                leading: const Icon(Icons.outbox_outlined),
                title: Text(l10n.unsentOperations(unsent)),
                onTap: () => context.go('/sync'),
              ),
            if (user?.isDriver ?? false)
              const _DeliveriesSummary()
            else
              const _VisitPlan(),
          ],
        ),
      ),
    );
  }
}

/// Starts and stops location tracking for the working day.
class _ShiftCard extends ConsumerWidget {
  const _ShiftCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tracking = ref.watch(locationTrackerProvider);
    final tracker = ref.read(locationTrackerProvider.notifier);
    return Card(
      margin: const EdgeInsets.all(16),
      child: SwitchListTile(
        key: const Key('today.shift'),
        value: tracking == TrackingState.on,
        onChanged: (on) => on ? tracker.start() : tracker.stop(),
        title: Text(l10n.shiftTitle),
        subtitle: Text(switch (tracking) {
          TrackingState.on => l10n.shiftOn,
          TrackingState.off => l10n.shiftOff,
          TrackingState.denied => l10n.shiftDenied,
        }),
        secondary: Icon(
          tracking == TrackingState.on
              ? Icons.location_on
              : Icons.location_off_outlined,
        ),
      ),
    );
  }
}

class _VisitPlan extends ConsumerWidget {
  const _VisitPlan();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final visits = ref.watch(todayVisitsProvider).value ?? const [];
    final done = visits.where((v) => v.visit.status == 'Completed').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            l10n.visitPlan(done, visits.length),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (visits.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.noVisits),
          ),
        for (final (:visit, :customer) in visits)
          _VisitTile(visit: visit, customerName: customer?.name),
      ],
    );
  }
}

class _VisitTile extends ConsumerWidget {
  const _VisitTile({required this.visit, required this.customerName});

  final Visit visit;
  final String? customerName;

  Future<void> _checkOut(BuildContext context, WidgetRef ref, int id) async {
    final l10n = AppLocalizations.of(context);
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.checkOut),
        content: TextField(
          key: const Key('visit.note'),
          controller: note,
          maxLines: 3,
          decoration: InputDecoration(labelText: l10n.visitNote),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('visit.checkout.confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (ok ?? false) {
      await ref
          .read(visitsRepositoryProvider)
          .checkOut(
            id,
            note: note.text.trim().isEmpty ? null : note.text.trim(),
          );
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    }
    note.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final id = visit.id;
    final status = visit.status;
    final action = switch (status) {
      'Planned' => FilledButton.tonal(
        key: ValueKey('visit.checkin.$id'),
        onPressed: () async {
          final here = await ref.read(deviceServicesProvider).currentPosition();
          await ref.read(visitsRepositoryProvider).checkIn(id, position: here);
          unawaited(ref.read(syncControllerProvider.notifier).syncNow());
        },
        child: Text(l10n.checkIn),
      ),
      'CheckedIn' => FilledButton(
        key: ValueKey('visit.checkout.$id'),
        onPressed: () => _checkOut(context, ref, id),
        child: Text(l10n.checkOut),
      ),
      _ => Icon(
        Icons.check_circle,
        color: Theme.of(context).colorScheme.primary,
        semanticLabel: l10n.visitDone,
      ),
    };
    return ListTile(
      key: ValueKey('visit.$id'),
      leading: CircleAvatar(child: Text('${visit.sequence}')),
      title: Text(customerName ?? '#${visit.customerId}'),
      subtitle: visit.note == null ? null : Text(visit.note!),
      trailing: action,
      onTap: () => context.go('/customers/${visit.customerId}'),
    );
  }
}

class _DeliveriesSummary extends ConsumerWidget {
  const _DeliveriesSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final stops = ref.watch(todayDeliveriesProvider).value ?? const [];
    final next = stops.where((d) => d.isOpen).firstOrNull;
    final done = stops.length - stops.where((d) => d.isOpen).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(l10n.deliveriesProgress(done, stops.length)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/deliveries'),
        ),
        if (next != null)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: ListTile(
              key: const Key('today.nextStop'),
              leading: const Icon(Icons.flag_outlined),
              title: Text(l10n.nextStop(next.customerName)),
              subtitle: Text([?next.address, ?next.city].join(', ')),
              onTap: () => context.go('/deliveries/${next.id}'),
            ),
          ),
      ],
    );
  }
}
