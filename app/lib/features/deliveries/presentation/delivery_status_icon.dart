import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/features/deliveries/domain/delivery_models.dart';
import 'package:field_sales/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

class DeliveryStatusIcon extends StatelessWidget {
  const DeliveryStatusIcon({required this.delivery, super.key});

  final Delivery delivery;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (icon, color, label) = switch (delivery.deliveryStatus) {
      DeliveryStatus.delivered => (
        Icons.check_circle,
        scheme.primary,
        l10n.deliveryDelivered,
      ),
      DeliveryStatus.failed => (
        Icons.cancel,
        scheme.error,
        l10n.deliveryFailed,
      ),
      DeliveryStatus.assigned => (
        Icons.radio_button_unchecked,
        scheme.outline,
        l10n.deliveryAssigned,
      ),
    };
    return Icon(icon, color: color, semanticLabel: label);
  }
}
