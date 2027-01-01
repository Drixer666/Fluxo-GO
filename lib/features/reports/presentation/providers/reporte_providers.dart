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

/// Datos para los gráficos de Reportes (Fase 4.4), calculados desde
/// Drift en el rango relativo a la fecha seleccionada.
class GraficosReportes {
  const GraficosReportes({
    required this.semanaActual,
    required this.semanaAnterior,
    required this.mesActual,
    required this.mesAnterior,
    required this.horas,
  });

  /// 7 totales diarios (día más viejo → fecha seleccionada).
  final List<double> semanaActual;

  /// Los 7 días previos a [semanaActual].
  final List<double> semanaAnterior;

  final double mesActual;
  final double mesAnterior;

  /// 24 cubetas horarias del día seleccionado.
  final List<double> horas;
}

/// Series de gráficos (semana/mes/horas) para la fecha dada.
final graficosReportesProvider = FutureProvider.family<GraficosReportes, DateTime>((
  ref,
  fecha,
) async {
  final ds = ref.watch(reporteDatasourceProvider);
  final dia = DateTime(fecha.year, fecha.month, fecha.day);
  String clave(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List<double> semanaDe(Map<String, double> totales, DateTime fin) => [
    for (var i = 6; i >= 0; i--)
      totales[clave(fin.subtract(Duration(days: i)))] ?? 0,
  ];

  final inicioSemana = dia.subtract(const Duration(days: 6));
  final inicioAnterior = dia.subtract(const Duration(days: 13));
  final semanaActualMapa = await ds.totalesPorDia(inicioSemana, dia);
  final semanaAnteriorMapa = await ds.totalesPorDia(
    inicioAnterior,
    inicioSemana.subtract(const Duration(days: 1)),
  );

  final inicioMes = DateTime(dia.year, dia.month, 1);
  final finMes = DateTime(dia.year, dia.month + 1, 0, 23, 59, 59);
  final inicioMesAnt = DateTime(dia.year, dia.month - 1, 1);
  final finMesAnt = DateTime(dia.year, dia.month, 0, 23, 59, 59);
  final mesActualMapa = await ds.totalesPorDia(inicioMes, finMes);
  final mesAnteriorMapa = await ds.totalesPorDia(inicioMesAnt, finMesAnt);
  double sumar(Map<String, double> m) =>
      m.values.fold<double>(0, (a, b) => a + b);

  final horas = await ds.ventasPorHora(dia, dia.add(const Duration(days: 1)));

  return GraficosReportes(
    semanaActual: semanaDe(semanaActualMapa, dia),
    semanaAnterior: semanaDe(
      semanaAnteriorMapa,
      inicioSemana.subtract(const Duration(days: 1)),
    ),
    mesActual: sumar(mesActualMapa),
    mesAnterior: sumar(mesAnteriorMapa),
    horas: horas,
  );
});
