import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/corte_caja.dart';
import '../repositories/caja_repository.dart';

/// Caso de uso: cerrar el turno activo con el arqueo de efectivo.
///
/// Delega el cálculo del corte (desglose por método + cuadre) al
/// repositorio, que lo ejecuta en una transacción. Sin Flutter ni Drift.
class CerrarCaja {
  final CajaRepository _repository;

  CerrarCaja(this._repository);

  Future<CorteCaja> call({
    required int turnoId,
    required double saldoReal,
  }) async {
    if (turnoId <= 0) {
      throw ValidationException('turnoId debe ser mayor a 0');
    }
    if (saldoReal < 0) {
      throw ValidationException('El saldo real no puede ser negativo');
    }
    return _repository.cerrar(turnoId: turnoId, saldoReal: saldoReal);
  }
}
