import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/features/cash_drawer/data/datasources/caja_local_datasource.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/corte_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/turno_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/repositories/caja_repository.dart';
import 'package:fluxo_go/licencia/dominio/licencia_guard.dart';

/// Implementación de [CajaRepository] sobre [CajaLocalDatasource].
class CajaRepositoryImpl implements CajaRepository {
  final CajaLocalDatasource _datasource;

  CajaRepositoryImpl(this._datasource);

  @override
  Future<TurnoCaja?> obtenerActiva() async {
    try {
      return await _datasource.obtenerActiva();
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error obteniendo caja activa: $e', s);
    }
  }

  @override
  Future<TurnoCaja> abrir({
    required String nombre,
    required int usuarioId,
    required double saldoInicial,
  }) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.abrir(
        nombre: nombre,
        usuarioId: usuarioId,
        saldoInicial: saldoInicial,
      );
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error abriendo caja: $e', s);
    }
  }

  @override
  Future<CorteCaja> cerrar({
    required int turnoId,
    required double saldoReal,
  }) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.cerrar(turnoId: turnoId, saldoReal: saldoReal);
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error cerrando caja $turnoId: $e', s);
    }
  }

  @override
  Future<List<TurnoCaja>> listarTurnos() async {
    try {
      return await _datasource.listarTurnos();
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error listando turnos: $e', s);
    }
  }

  @override
  Future<List<CorteCaja>> listarCortes() async {
    try {
      return await _datasource.listarCortes();
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error listando cortes: $e', s);
    }
  }
}
