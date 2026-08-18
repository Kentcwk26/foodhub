import 'package:intl/intl.dart';

String money(int cents) {
  final value = cents / 100.0;
  return NumberFormat.currency(symbol: 'RM ', decimalDigits: 2).format(value);
}

String formatMoney(int cents) => money(cents);

int roundToIncrement(int cents, int increment) {
  if (increment <= 1) return cents;
  return ((cents / increment).round()) * increment;
}
