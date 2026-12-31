import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/features/auth/presentation/providers/auth_providers.dart';
import 'package:fluxo_go/features/cash_drawer/presentation/providers/caja_providers.dart';
import 'package:fluxo_go/features/customers/presentation/providers/cliente_providers.dart';
import 'package:fluxo_go/features/inventory/presentation/providers/movimiento_providers.dart';
import 'package:fluxo_go/features/products/presentation/providers/producto_providers.dart';
import 'package:fluxo_go/features/reports/presentation/providers/reporte_providers.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/features/sync/data/repositories/sync_repository_impl.dart';
import 'package:fluxo_go/features/sync/data/sync_service.dart';
import 'package:fluxo_go/features/sync/domain/entities/estado_sync.dart';
import 'package:fluxo_go/features/sync/domain/repositories/sync_repository.dart';

/// Repositorio del motor de sync (Drift = fuente principal, Supabase =
/// réplica del dueño). Reutiliza la MISMA [appDatabaseProvider] de
/// Ventas: una única conexión abierta a `fluxo_go.db`.
final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  return SyncRepositoryImpl(
    ref.watch(appDatabaseProvider),
    ref.watch(authRepositoryProvider),
  );
});

/// Servicio de disparadores (lifecycle, red, debounce, post-login).
/// Se adjunta/desadjunta desde la raíz (app.dart).
final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(
    ref.watch(syncRepositoryProvider),
    ref.watch(authRepositoryProvider),
  );
});

/// Estado observable del sync (Ajustes + indicador del shell).
final syncStateProvider = StreamProvider<EstadoSync>((ref) {
  return ref.watch(syncRepositoryProvider).estados;
});

/// Efectos post-pull: cuando un ciclo completa y cambia [ultimaSync],
/// invalida los providers de lectura de todos los módulos afectados
/// para que las pantallas reflejen los datos traídos de la nube.
/// Se mona desde la raíz (app.dart).
final syncEfectosProvider = Provider<void>((ref) {
  ref.listen<AsyncValue<EstadoSync>>(syncStateProvider, (prev, next) {
    final anterior = prev?.valueOrNull?.ultimaSync;
    final actual = next.valueOrNull?.ultimaSync;
    if (actual == null || actual == anterior) return;
    // Productos / catálogo
    ref.invalidate(listarProductosProvider);
    ref.invalidate(buscarProductosProvider);
    ref.invalidate(catalogoProductosProvider);
    ref.invalidate(busquedaProductosProvider);
    // Clientes / fiados
    ref.invalidate(listarClientesProvider);
    ref.invalidate(buscarClientesProvider);
    ref.invalidate(clientesActivosProvider);
    ref.invalidate(busquedaClientesProvider);
    ref.invalidate(listarFiadosProvider);
    ref.invalidate(fiadosPendientesProvider);
    // Ventas / historial
    ref.invalidate(listarVentasProvider);
    ref.invalidate(historialRefreshProvider);
    // Caja / cortes
    ref.invalidate(turnoActivoProvider);
    ref.invalidate(obtenerCajaActivaProvider);
    ref.invalidate(cortesProvider);
    ref.invalidate(listarCortesProvider);
    // Inventario
    ref.invalidate(movimientosRecientesProvider);
    ref.invalidate(historialProductoProvider);
    // Reportes
    ref.invalidate(obtenerResumenDiaProvider);
  });
});
