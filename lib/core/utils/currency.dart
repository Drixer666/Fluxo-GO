import 'package:intl/intl.dart';

/// Formateo de moneda y utilidades monetarias.
///
/// El símbolo es configurable por negocio (Fase 1: onboarding/Ajustes →
/// `NegocioConfig.simboloMoneda`); por defecto `S/` (PEN). Lo aplica la
/// raíz (`app.dart`) al cargar la configuración.
class CurrencyUtils {
  CurrencyUtils._();

  static String _simbolo = 'S/';
  static NumberFormat _currencyFormat = NumberFormat.simpleCurrency(
    name: 'S/',
    decimalDigits: 2,
  );

  /// Símbolo monetario vigente.
  static String get simbolo => _simbolo;

  /// Cambia el símbolo (y reconstruye el formateador si cambió).
  static void setSimbolo(String nuevo) {
    final valor = nuevo.trim();
    if (valor.isEmpty || valor == _simbolo) return;
    _simbolo = valor;
    _currencyFormat = NumberFormat.simpleCurrency(
      name: valor,
      decimalDigits: 2,
    );
  }

  static String format(double amount) => _currencyFormat.format(amount);

  static String formatRaw(double amount) =>
      NumberFormat('#,##0.00', 'es_PE').format(amount);

  /// Redondea a 2 decimales para evitar problemas de punto flotante en cobros.
  static double round2(double amount) =>
      double.parse(amount.toStringAsFixed(2));
}
