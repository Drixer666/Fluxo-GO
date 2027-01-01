import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/movimiento_stock.dart';
import '../repositories/movimiento_repository.dart';

/// Caso de uso: entrada de inventario por compra/conteo.
class RegistrarEntrada {
  final MovimientoRepository _repository;

  RegistrarEntrada(this._repository);

  Future<MovimientoStock> call({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
  }) async {
    _validarComun(productoId, cantidad, motivo, usuarioId);
    return _repository.registrarEntrada(
      productoId: productoId,
      cantidad: cantidad,
      motivo: motivo.trim(),
      usuarioId: usuarioId,
    );
  }

  static void _validarComun(
    int productoId,
    double cantidad,
    String motivo,
    int usuarioId,
  ) {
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
  }
}
