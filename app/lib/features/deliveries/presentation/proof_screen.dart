import 'dart:async';
import 'dart:io';

import 'package:field_sales/core/device/device_services.dart';
import 'package:field_sales/core/sync/sync_controller.dart';
import 'package:field_sales/features/deliveries/data/deliveries_providers.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:signature/signature.dart';

/// Proof of delivery: recipient name, a photo and a signature. Saved locally
/// first; the upload goes through the outbox with retries.
class ProofScreen extends ConsumerStatefulWidget {
  const ProofScreen({required this.deliveryId, super.key});

  final int deliveryId;

  @override
  ConsumerState<ProofScreen> createState() => _ProofScreenState();
}

class _ProofScreenState extends ConsumerState<ProofScreen> {
  final _recipient = TextEditingController();
  final _note = TextEditingController();
  late final SignatureController _signature = SignatureController(
    exportBackgroundColor: Colors.white,
  )..addListener(() => setState(() {}));
  String? _photoPath;
  bool _saving = false;

  @override
  void dispose() {
    _recipient.dispose();
    _note.dispose();
    _signature.dispose();
    super.dispose();
  }

  bool get _valid =>
      _recipient.text.trim().isNotEmpty &&
      _photoPath != null &&
      _signature.isNotEmpty;

  Future<void> _takePhoto() async {
    final path = await ref
        .read(deviceServicesProvider)
        .takePhoto('delivery_${widget.deliveryId}_photo');
    if (path != null && mounted) setState(() => _photoPath = path);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final device = ref.read(deviceServicesProvider);
    final png = await _signature.toPngBytes();
    final signaturePath = await device.saveBytes(
      'delivery_${widget.deliveryId}_signature.png',
      png!,
    );
    final position = await device.currentPosition();
    await ref
        .read(deliveriesRepositoryProvider)
        .complete(
          id: widget.deliveryId,
          recipientName: _recipient.text.trim(),
          note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          photoPath: _photoPath!,
          signaturePath: signaturePath,
          position: position,
        );
    unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    if (mounted) context.go('/deliveries/${widget.deliveryId}');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.proofTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('proof.recipient'),
            controller: _recipient,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l10n.recipientName),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const Key('proof.photo'),
            onPressed: _takePhoto,
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(_photoPath == null ? l10n.takePhoto : l10n.retakePhoto),
          ),
          if (_photoPath case final path?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(path),
                  height: 160,
                  fit: BoxFit.cover,
                  cacheHeight: 320,
                ),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: Text(l10n.signature)),
              TextButton(
                onPressed: _signature.clear,
                child: Text(l10n.clear),
              ),
            ],
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: scheme.outline),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Signature(
              key: const Key('proof.signature'),
              controller: _signature,
              height: 180,
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _note,
            decoration: InputDecoration(labelText: l10n.noteOptional),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            key: const Key('proof.save'),
            onPressed: _valid && !_saving ? _save : null,
            child: Text(l10n.completeDelivery),
          ),
        ),
      ),
    );
  }
}
