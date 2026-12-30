import 'package:fluxo_go/core/errors/app_exception.dart';
import '../repositories/venta_repository.dart';

/// Caso de uso: listado ligero de ventas (resumen, sin ítems ni pagos).
///
/// Retorna [VentaResumen] con filtros opcionales por rango de fechas y
/// estado de sincronización. Consulta de solo lectura; no modifica datos.
///
/// Validaciones de dominio (sin Flutter ni Drift):
/// - Si se proporciona `desde`, debe ser anterior o igual a `hasta` (si este
///   último se proporciona).
class ListarVentas {
  final VentaRepository _repository;

  ListarVentas(this._repository);

  /// Ejecuta el listado de ventas resumen.
  ///
  /// Filtros opcionales:
  /// - [desde]: fecha mínima (inclusive).
  /// - [hasta]: fecha máxima (inclusive).
  /// - [soloSincronizados]: si es true, solo ventas ya sincronizadas; si false,
  ///   solo pendientes; si null, ambas.
  ///
  /// Lanza [ValidationException] si `desde` es posterior a `hasta`.
  /// Lanza [DatabaseException] si la consulta falla.
  Future<List<VentaResumen>> call({
    DateTime? desde,
    DateTime? hasta,
    bool? soloSincronizados,
  }) async {
    _validarFechas(desde, hasta);

    return _repository.listarVentasResumen(
      desde: desde,
      hasta: hasta,
      soloSincronizados: soloSincronizados,
    );
  }

  void _validarFechas(DateTime? desde, DateTime? hasta) {
    if (desde != null && hasta != null && desde.isAfter(hasta)) {
      throw ValidationException(
        'la fecha desde no puede ser posterior a la fecha hasta',
      );
    }
  }
}
