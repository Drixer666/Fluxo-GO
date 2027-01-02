import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/features/customers/data/datasources/fiado_local_datasource.dart';
import 'package:fluxo_go/features/customers/domain/entities/fiado_credito.dart';
import 'package:fluxo_go/features/customers/domain/repositories/fiado_repository.dart';
import 'package:fluxo_go/licencia/dominio/licencia_guard.dart';

/// Implementación de [FiadoRepository] sobre [FiadoLocalDatasource].
class FiadoRepositoryImpl implements FiadoRepository {
  final FiadoLocalDatasource _datasource;

  FiadoRepositoryImpl(this._datasource);

  @override
  Future<List<FiadoCredito>> listar({int? clienteId, String? estado}) async {
    try {
      return await _datasource.listar(clienteId: clienteId, estado: estado);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error listando fiados: $e', s);
    }
  }

  @override
  Future<FiadoCredito?> obtenerPorId(int id) async {
    try {
      return await _datasource.obtenerPorId(id);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error obteniendo fiado $id: $e', s);
    }
  }

  @override
  Future<FiadoCredito> registrarAbono({
    required int fiadoId,
    required double monto,
    required String metodoCodigo,
    String? referencia,
  }) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.registrarAbono(
        fiadoId: fiadoId,
        monto: monto,
        metodoCodigo: metodoCodigo,
        referencia: referencia,
      );
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException(
        'Error registrando abono al fiado $fiadoId: $e',
        s,
      );
    }
  }
}
