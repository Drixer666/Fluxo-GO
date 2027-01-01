import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/movimiento_stock.dart';
import '../repositories/movimiento_repository.dart';

/// Caso de uso: historial de movimientos de un producto (reciente primero).
class ObtenerHistorialProducto {
  final MovimientoRepository _repository;

  ObtenerHistorialProducto(this._repository);

  Future<List<MovimientoStock>> call(int productoId) {
    if (productoId <= 0) {
      throw ValidationException('productoId debe ser mayor a 0');
    }
    return _repository.historialPorProducto(productoId);
  }
}
