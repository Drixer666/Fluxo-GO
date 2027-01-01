import 'package:fluxo_go/core/errors/app_exception.dart';

import '../repositories/venta_repository.dart';

/// Caso de uso: anular una venta conservando el registro histórico.
///
/// No borra nada: la venta queda `estado = 'anulada'` con motivo,
/// fecha y usuario que anula. La reversión atómica (stock, caja y
/// fiados) la ejecuta la capa data dentro de una transacción Drift.
///
/// Validaciones de dominio (sin Flutter ni Drift):
/// - `ventaId` positivo.
/// - `motivo`: obligatorio, mínimo 3 caracteres tras trim.
/// - `usuarioId` positivo (el administrador que autoriza la anulación).
///
/// Lanza [ValidationException] si alguna regla falla o la venta ya fue
/// anulada; [DatabaseException] si la transacción falla.
class AnularVenta {
  final VentaRepository _repository;

  AnularVenta(this._repository);

  Future<void> call({
    required int ventaId,
    required String motivo,
    required int usuarioId,
  }) {
    if (ventaId <= 0) {
      throw ValidationException('El id de la venta debe ser mayor a 0');
    }
    final texto = motivo.trim();
    if (texto.length < 3) {
      throw ValidationException(
        'El motivo de anulación es obligatorio (mínimo 3 caracteres)',
      );
    }
    if (usuarioId <= 0) {
      throw ValidationException(
        'Se requiere el usuario administrador que anula',
      );
    }
    return _repository.anularVenta(
      ventaId: ventaId,
      motivo: texto,
      usuarioId: usuarioId,
    );
  }
}
