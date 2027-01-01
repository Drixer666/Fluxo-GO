import 'package:fluxo_go/core/errors/app_exception.dart';

import '../repositories/venta_repository.dart';

/// Caso de uso: listado ligero de ventas (resumen, sin ítems ni pagos).
///
/// Retorna [VentaResumen] con filtros opcionales por rango de fechas,
/// sincronización, método de pago y estado. Consulta de solo lectura;
/// no modifica datos. Orden: más recientes primero.
///
/// Validaciones de dominio (sin Flutter ni Drift):
/// - Si se proporciona `desde`, debe ser anterior o igual a `hasta`.
/// - `estado` (si se filtra) debe ser 'completada' o 'anulada'.
/// - `metodoPago` (si se filtra) debe ser un código conocido.
class ListarVentas {
  /// Métodos de pago válidos para filtrar (deben coincidir con
  /// `AppConstants` y los `metodoCodigo` de `pagos_venta`).
  static const List<String> metodosValidos = [
    'efectivo',
    'yape',
    'plin',
    'tarjeta',
    'transferencia',
    'fiado',
    'mixto',
  ];

  static const List<String> estadosValidos = ['completada', 'anulada'];

  final VentaRepository _repository;

  ListarVentas(this._repository);

  /// Ejecuta el listado de ventas resumen.
  ///
  /// Filtros opcionales:
  /// - [desde]/[hasta]: rango de fechas (inclusive).
  /// - [soloSincronizados]: true solo sincronizadas, false solo
  ///   pendientes, null ambas.
  /// - [metodoPago]: código de método (ver [metodosValidos]).
  /// - [estado]: 'completada' (vigente) o 'anulada'.
  ///
  /// Lanza [ValidationException] si los filtros son inválidos.
  Future<List<VentaResumen>> call({
    DateTime? desde,
    DateTime? hasta,
    bool? soloSincronizados,
    String? metodoPago,
    String? estado,
  }) async {
    _validarFechas(desde, hasta);

    final metodo = metodoPago?.trim();
    if (metodo != null &&
        metodo.isNotEmpty &&
        !metodosValidos.contains(metodo)) {
      throw ValidationException(
        'metodoPago inválido para filtrar: $metodoPago',
      );
    }

    final estadoFiltro = estado?.trim();
    if (estadoFiltro != null &&
        estadoFiltro.isNotEmpty &&
        !estadosValidos.contains(estadoFiltro)) {
      throw ValidationException(
        'estado inválido para filtrar: $estado (usa completada|anulada)',
      );
    }

    return _repository.listarVentasResumen(
      desde: desde,
      hasta: hasta,
      soloSincronizados: soloSincronizados,
      metodoPago: (metodo == null || metodo.isEmpty) ? null : metodo,
      estado: (estadoFiltro == null || estadoFiltro.isEmpty)
          ? null
          : estadoFiltro,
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
