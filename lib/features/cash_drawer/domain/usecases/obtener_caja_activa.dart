import '../entities/turno_caja.dart';
import '../repositories/caja_repository.dart';

/// Caso de uso: obtener el turno de caja activo, si existe.
///
/// Es la fuente del `cajaId`/`usuarioId` que consume el POS al cobrar.
/// Sin imports de Flutter ni Drift.
class ObtenerCajaActiva {
  final CajaRepository _repository;

  ObtenerCajaActiva(this._repository);

  Future<TurnoCaja?> call() => _repository.obtenerActiva();
}
