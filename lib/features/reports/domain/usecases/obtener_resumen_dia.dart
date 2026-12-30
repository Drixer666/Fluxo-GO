import 'package:fluxo_go/core/errors/app_exception.dart';
import '../entities/resumen_dia.dart';
import '../repositories/reporte_repository.dart';

/// Caso de uso: resumen agregado de un día para el tablero.
///
/// Normaliza [fecha] a los límites del día local (00:00 hasta
/// 23:59:59.999) y delega la agregación en el repositorio. Consulta
/// de solo lectura; no modifica datos.
///
/// Validaciones de dominio (sin Flutter ni Drift):
/// - La fecha normalizada siempre cumple `desde <= hasta`; se valida
///   de todos modos por contrato.
class ObtenerResumenDia {
  final ReporteRepository _repository;

  ObtenerResumenDia(this._repository);

  Future<ResumenDia> call({required DateTime fecha}) {
    final desde = DateTime(fecha.year, fecha.month, fecha.day);
    final hasta = DateTime(
      fecha.year,
      fecha.month,
      fecha.day,
      23,
      59,
      59,
      999,
    );

    if (desde.isAfter(hasta)) {
      throw ValidationException('Rango de fechas inválido');
    }

    return _repository.resumenDia(desde: desde, hasta: hasta);
  }
}
