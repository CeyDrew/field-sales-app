import 'dart:convert';

import 'package:field_sales/core/database/database_provider.dart';

enum DeliveryStatus { assigned, delivered, failed }

/// Server reason codes for a delivery that could not be made.
enum FailureReason {
  customerAbsent('CustomerAbsent'),
  addressNotFound('AddressNotFound'),
  refused('Refused'),
  damaged('Damaged'),
  other('Other')
  ;

  const FailureReason(this.code);

  final String code;
}

typedef DeliveryItem = ({String productName, int quantity, String unit});

extension DeliveryX on Delivery {
  DeliveryStatus get deliveryStatus => switch (status) {
    'Delivered' => DeliveryStatus.delivered,
    'Failed' => DeliveryStatus.failed,
    _ => DeliveryStatus.assigned,
  };

  bool get isOpen => deliveryStatus == DeliveryStatus.assigned;

  List<DeliveryItem> get items => [
    for (final raw
        in (jsonDecode(itemsJson) as List<dynamic>)
            .cast<Map<String, dynamic>>())
      (
        productName: raw['productName'] as String? ?? '',
        quantity: (raw['quantity'] as num? ?? 0).toInt(),
        unit: raw['unit'] as String? ?? '',
      ),
  ];
}
