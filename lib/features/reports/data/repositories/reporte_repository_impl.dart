import 'package:fluxo_go/core/errors/app_exception.dart';
import '../../domain/entities/resumen_dia.dart';
import '../../domain/repositories/reporte_repository.dart';
import '../datasources/reporte_local_datasource.dart';

/// Implementación local (Drift/SQLite) del repositorio de reportes.
///
/// Delega en [ReporteLocalDatasource], que concentra las agregaciones.
class ReporteRepositoryImpl implements ReporteRepository {
  final ReporteLocalDatasource _datasource;

  ReporteRepositoryImpl(this._datasource);

  @override
  Future<ResumenDia> resumenDia({
    required DateTime desde,
    required DateTime hasta,
  }) async {
    try {
      return await _datasource.resumenDia(desde: desde, hasta: hasta);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException(
        'Error calculando el resumen del día: $e',
        s,
      );
    }
  }
}
