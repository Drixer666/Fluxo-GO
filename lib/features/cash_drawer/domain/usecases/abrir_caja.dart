import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/turno_caja.dart';
import '../repositories/caja_repository.dart';

/// Caso de uso: abrir un turno de caja.
///
/// Valida nombre, usuario y saldo inicial; la unicidad del turno abierto
/// la garantiza el repositorio/datasource. Sin Flutter ni Drift.
class AbrirCaja {
  final CajaRepository _repository;

  AbrirCaja(this._repository);

  Future<TurnoCaja> call({
    required String nombre,
    required int usuarioId,
    required double saldoInicial,
  }) async {
    final nombreNormalizado = nombre.trim();
    if (nombreNormalizado.isEmpty) {
      throw ValidationException('El nombre de la caja es obligatorio');
    }
    if (usuarioId <= 0) {
      throw ValidationException('usuarioId debe ser mayor a 0');
    }
    if (saldoInicial < 0) {
      throw ValidationException('El saldo inicial no puede ser negativo');
    }

    final activa = await _repository.obtenerActiva();
    if (activa != null) {
      throw ValidationException(
        'Ya hay una caja abierta: ${activa.nombre} '
        '(id ${activa.id}). Ciérrala antes de abrir otra.',
      );
    }

    return _repository.abrir(
      nombre: nombreNormalizado,
      usuarioId: usuarioId,
      saldoInicial: saldoInicial,
    );
  }
}
