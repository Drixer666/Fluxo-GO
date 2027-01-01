import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/movimiento_stock.dart';
import '../repositories/movimiento_repository.dart';

/// Caso de uso: devolución de mercadería (suma stock al producto).
class RegistrarDevolucion {
  final MovimientoRepository _repository;

  RegistrarDevolucion(this._repository);

  Future<MovimientoStock> call({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
    int? referenciaId,
  }) async {
    if (productoId <= 0) {
      throw ValidationException('productoId debe ser mayor a 0');
    }
    if (cantidad <= 0) {
      throw ValidationException('La cantidad debe ser mayor a 0');
    }
    if (motivo.trim().isEmpty) {
      throw ValidationException('El motivo es obligatorio');
    }
    if (usuarioId <= 0) {
      throw ValidationException('usuarioId debe ser mayor a 0');
    }
    return _repository.registrarDevolucion(
      productoId: productoId,
      cantidad: cantidad,
      motivo: motivo.trim(),
      usuarioId: usuarioId,
      referenciaId: referenciaId,
    );
  }
}
