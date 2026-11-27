import 'dart:async';

import 'package:field_sales/core/router/app_router.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/deliveries/data/deliveries_providers.dart';
import 'package:field_sales/features/deliveries/domain/delivery_models.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

class DeliveryDetailScreen extends ConsumerStatefulWidget {
  const DeliveryDetailScreen({required this.deliveryId, super.key});

  final int deliveryId;

  @override
  ConsumerState<DeliveryDetailScreen> createState() =>
      _DeliveryDetailScreenState();
}

class _DeliveryDetailScreenState extends ConsumerState<DeliveryDetailScreen> {
  bool? _labelVerified;

  Future<void> _scanLabel(String orderNumber) async {
    final code = await context.push<String>(Routes.scan);
    if (code == null || !mounted) return;
    setState(() => _labelVerified = code.trim() == orderNumber);
  }

  Future<void> _fail() async {
    final result = await showModalBottomSheet<(FailureReason, String?)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _FailSheet(),
    );
    if (result == null) return;
    final (reason, note) = result;
    await ref
        .read(deliveriesRepositoryProvider)
        .fail(id: widget.deliveryId, reason: reason, note: note);
    unawaited(ref.read(syncControllerProvider.notifier).syncNow());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final d = ref.watch(deliveryProvider(widget.deliveryId)).value;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l10n.noResults)),
      );
    }
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(d.orderNumber)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          ListTile(
            title: Text(
              d.customerName,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            subtitle: Text([?d.address, ?d.city].join(', ')),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                if (d.phone case final phone?)
                  ActionChip(
                    avatar: const Icon(Icons.phone, size: 18),
                    label: Text(l10n.call),
                    onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
                  ),
                if (d.latitude != null && d.longitude != null)
                  ActionChip(
                    avatar: const Icon(Icons.navigation_outlined, size: 18),
                    label: Text(l10n.navigate),
                    onPressed: () => launchUrl(
                      Uri.parse(
                        'geo:${d.latitude},${d.longitude}?q=${d.latitude},${d.longitude}',
                      ),
                    ),
                  ),
                ActionChip(
                  key: const Key('delivery.scan'),
                  avatar: const Icon(Icons.qr_code_scanner, size: 18),
                  label: Text(l10n.scanLabel),
                  onPressed: () => _scanLabel(d.orderNumber),
                ),
              ],
            ),
          ),
          if (_labelVerified case final verified?)
            ListTile(
              key: const Key('delivery.scanResult'),
              leading: Icon(
                verified ? Icons.verified : Icons.error_outline,
                color: verified ? scheme.primary : scheme.error,
              ),
              title: Text(verified ? l10n.labelMatches : l10n.labelMismatch),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              l10n.items,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final item in d.items)
            ListTile(
              dense: true,
              title: Text(item.productName),
              trailing: Text('${item.quantity} ${item.unit}'),
            ),
          if (!d.isOpen) ...[
            const Divider(),
            ListTile(
              leading: Icon(
                d.deliveryStatus == DeliveryStatus.delivered
                    ? Icons.check_circle
                    : Icons.cancel,
              ),
              title: Text(
                d.deliveryStatus == DeliveryStatus.delivered
                    ? l10n.deliveredTo(
                        d.recipientName ?? '',
                        d.deliveredAt == null
                            ? ''
                            : DateFormat.Hm(
                                l10n.localeName,
                              ).format(d.deliveredAt!.toLocal()),
                      )
                    : l10n.failedBecause(
                        _reasonLabel(l10n, d.failureReason),
                      ),
              ),
              subtitle: d.note == null ? null : Text(d.note!),
            ),
          ],
        ],
      ),
      bottomNavigationBar: d.isOpen
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        key: const Key('delivery.fail'),
                        onPressed: _fail,
                        child: Text(l10n.cannotDeliver),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        key: const Key('delivery.complete'),
                        onPressed: () =>
                            context.go('/deliveries/${d.id}/proof'),
                        child: Text(l10n.deliver),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}

String reasonLabelFor(AppLocalizations l10n, FailureReason reason) =>
    switch (reason) {
      FailureReason.customerAbsent => l10n.reasonCustomerAbsent,
      FailureReason.addressNotFound => l10n.reasonAddressNotFound,
      FailureReason.refused => l10n.reasonRefused,
      FailureReason.damaged => l10n.reasonDamaged,
      FailureReason.other => l10n.reasonOther,
    };

String _reasonLabel(AppLocalizations l10n, String? code) {
  final reason = FailureReason.values.where((r) => r.code == code).firstOrNull;
  return reason == null ? (code ?? '') : reasonLabelFor(l10n, reason);
}

class _FailSheet extends StatefulWidget {
  const _FailSheet();

  @override
  State<_FailSheet> createState() => _FailSheetState();
}

class _FailSheetState extends State<_FailSheet> {
  FailureReason? _reason;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final needsNote = _reason == FailureReason.other;
    final valid =
        _reason != null && (!needsNote || _note.text.trim().isNotEmpty);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.cannotDeliver,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          RadioGroup<FailureReason>(
            groupValue: _reason,
            onChanged: (r) => setState(() => _reason = r),
            child: Column(
              children: [
                for (final r in FailureReason.values)
                  RadioListTile<FailureReason>(
                    key: ValueKey('reason.${r.code}'),
                    value: r,
                    title: Text(reasonLabelFor(l10n, r)),
                  ),
              ],
            ),
          ),
          TextField(
            key: const Key('fail.note'),
            controller: _note,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: needsNote ? l10n.noteRequired : l10n.noteOptional,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('fail.submit'),
            onPressed: valid
                ? () => Navigator.of(context).pop((
                    _reason!,
                    _note.text.trim().isEmpty ? null : _note.text.trim(),
                  ))
                : null,
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}
