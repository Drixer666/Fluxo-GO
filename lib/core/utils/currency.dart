import 'package:intl/intl.dart';

/// Formateo de moneda PEN y utilidades monetarias.
class CurrencyUtils {
  CurrencyUtils._();

  static final NumberFormat _currencyFormat = NumberFormat.simpleCurrency(
    name: 'S/',
    decimalDigits: 2,
  );

  static String format(double amount) => _currencyFormat.format(amount);

  static String formatRaw(double amount) =>
      NumberFormat('#,##0.00', 'es_PE').format(amount);

  /// Redondea a 2 decimales para evitar problemas de punto flotante en cobros.
  static double round2(double amount) =>
      double.parse(amount.toStringAsFixed(2));
}
