import 'package:intl/intl.dart';

/// Server sends decimals with two places; the device stores integer kuruş.
int toCents(num value) => (value * 100).round();

double fromCents(int cents) => cents / 100;

String formatMoney(int cents, {String locale = 'tr_TR'}) =>
    NumberFormat.currency(locale: locale, symbol: '₺').format(cents / 100);

/// Same rounding as the server (`OrderLine.CalculateTotal`): half away from
/// zero on the final kuruş.
int lineTotalCents(int quantity, int unitPriceCents, double discountRate) =>
    (quantity * unitPriceCents * (1 - discountRate)).round();
