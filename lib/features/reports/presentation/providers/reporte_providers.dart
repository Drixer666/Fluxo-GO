import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart'
    show appDatabaseProvider;
import '../../data/datasources/reporte_local_datasource.dart';
import '../../data/repositories/reporte_repository_impl.dart';
import '../../domain/repositories/reporte_repository.dart';
import '../../domain/usecases/obtener_resumen_dia.dart';

/// DI del feature reportes (mismo patrón que el resto del proyecto:
/// `appDatabaseProvider` compartido de la capa sales).

final reporteDatasourceProvider = Provider<ReporteLocalDatasource>((ref) {
  return ReporteLocalDatasource(ref.watch(appDatabaseProvider));
});

final reporteRepositoryProvider = Provider<ReporteRepository>((ref) {
  return ReporteRepositoryImpl(ref.watch(reporteDatasourceProvider));
});

final obtenerResumenDiaProvider = Provider<ObtenerResumenDia>((ref) {
  return ObtenerResumenDia(ref.watch(reporteRepositoryProvider));
});
