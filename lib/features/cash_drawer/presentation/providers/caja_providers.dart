import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/features/cash_drawer/data/datasources/caja_local_datasource.dart';
import 'package:fluxo_go/features/cash_drawer/data/datasources/gasto_local_datasource.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/gasto_caja.dart';
import 'package:fluxo_go/features/cash_drawer/data/repositories/caja_repository_impl.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/corte_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/turno_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/repositories/caja_repository.dart';
import 'package:fluxo_go/features/cash_drawer/domain/usecases/abrir_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/usecases/cerrar_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/usecases/listar_cortes.dart';
import 'package:fluxo_go/features/cash_drawer/domain/usecases/obtener_caja_activa.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';

/// Datasource de caja sobre la única [AppDatabase] de la app
/// (`appDatabaseProvider` vive en Ventas para compartir la conexión).
final cajaDatasourceProvider = Provider<CajaLocalDatasource>((ref) {
  return CajaLocalDatasource(ref.watch(appDatabaseProvider));
});

/// Repositorio de caja (implementación data).
final cajaRepositoryProvider = Provider<CajaRepository>((ref) {
  return CajaRepositoryImpl(ref.watch(cajaDatasourceProvider));
});

/// Caso de uso: abrir caja.
final abrirCajaProvider = Provider<AbrirCaja>((ref) {
  return AbrirCaja(ref.watch(cajaRepositoryProvider));
});

/// Caso de uso: cerrar caja con arqueo.
final cerrarCajaProvider = Provider<CerrarCaja>((ref) {
  return CerrarCaja(ref.watch(cajaRepositoryProvider));
});

/// Caso de uso: obtener la caja activa.
final obtenerCajaActivaProvider = Provider<ObtenerCajaActiva>((ref) {
  return ObtenerCajaActiva(ref.watch(cajaRepositoryProvider));
});

/// Caso de uso: listar cortes.
final listarCortesProvider = Provider<ListarCortes>((ref) {
  return ListarCortes(ref.watch(cajaRepositoryProvider));
});

/// Turno activo para el POS (`invalidar` tras abrir/cerrar).
final turnoActivoProvider = FutureProvider<TurnoCaja?>((ref) {
  return ref.watch(obtenerCajaActivaProvider).call();
});

/// Cortes registrados, del más reciente al más antiguo.
final cortesProvider = FutureProvider<List<CorteCaja>>((ref) {
  return ref.watch(listarCortesProvider).call();
});

// ===========================================================================
// Egresos de caja (Fase 2)
// ===========================================================================

/// Datasource de egresos sobre la misma conexión.
final gastoDatasourceProvider = Provider<GastoLocalDatasource>((ref) {
  return GastoLocalDatasource(ref.watch(appDatabaseProvider));
});

/// Egresos de un turno (del más reciente al más antiguo).
final gastosTurnoProvider = FutureProvider.family<List<GastoCaja>, int>((
  ref,
  turnoId,
) {
  return ref.watch(gastoDatasourceProvider).listarPorTurno(turnoId);
});

/// Desglose exacto por medio de pago del turno activo (suma de
/// `pagos_venta.monto` por código, misma convención que el corte).
final desgloseMetodosTurnoProvider =
    FutureProvider.family<Map<String, double>, int>((ref, turnoId) {
      return ref.watch(cajaDatasourceProvider).desglosePorMetodo(turnoId);
    });
