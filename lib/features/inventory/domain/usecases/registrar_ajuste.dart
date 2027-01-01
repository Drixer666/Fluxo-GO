import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/movimiento_stock.dart';
import '../repositories/movimiento_repository.dart';

/// Caso de uso: ajuste de inventario a un stock absoluto (conteo físico).
///
/// `nuevoStock` es el objetivo tras el conteo; el delta contra el stock
/// registrado se calcula en el datasource (ajuste sin cambio = error).
class RegistrarAjuste {
  final MovimientoRepository _repository;

  RegistrarAjuste(this._repository);

  Future<MovimientoStock> call({
    required int productoId,
    required double nuevoStock,
    required String motivo,
    required int usuarioId,
  }) async {
    if (productoId <= 0) {
      throw ValidationException('productoId debe ser mayor a 0');
    }
    if (nuevoStock < 0) {
      throw ValidationException('El nuevo stock no puede ser negativo');
    }
    if (motivo.trim().isEmpty) {
      throw ValidationException('El motivo es obligatorio');
    }
    if (usuarioId <= 0) {
      throw ValidationException('usuarioId debe ser mayor a 0');
    }
    return _repository.registrarAjuste(
      productoId: productoId,
      nuevoStock: nuevoStock,
      motivo: motivo.trim(),
      usuarioId: usuarioId,
    );
  }
}
