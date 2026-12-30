import '../entities/resumen_dia.dart';

/// Contrato del repositorio de reportes (solo lectura).
///
/// Todas las agregaciones se calculan sobre ventas **vigentes** del
/// período; las anuladas se reportan por separado.
abstract class ReporteRepository {
  /// Resumen agregado del rango [desde]..[hasta] (inclusive).
  ///
  /// [desde] y [hasta] se normalizan a los límites del día en la
  /// implementación (00:00 y 23:59:59.999 locales).
  Future<ResumenDia> resumenDia({
    required DateTime desde,
    required DateTime hasta,
  });
}
