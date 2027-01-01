import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/movimiento_stock.dart';
import '../repositories/movimiento_repository.dart';

/// Caso de uso: salida de inventario (merma, daño, uso interno, etc.).
///
/// El stock resultante puede quedar negativo: queda trazado y alertado
/// en UI, sin bloquear el registro (misma política que en Ventas).
class RegistrarSalida {
  final MovimientoRepository _repository;

  RegistrarSalida(this._repository);

  Future<MovimientoStock> call({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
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
    return _repository.registrarSalida(
      productoId: productoId,
      cantidad: cantidad,
      motivo: motivo.trim(),
      usuarioId: usuarioId,
    );
  }
}
