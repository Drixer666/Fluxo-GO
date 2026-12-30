import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/features/inventory/data/datasources/movimiento_local_datasource.dart';
import 'package:fluxo_go/features/inventory/data/repositories/movimiento_repository_impl.dart';
import 'package:fluxo_go/features/inventory/domain/entities/movimiento_stock.dart';
import 'package:fluxo_go/features/inventory/domain/repositories/movimiento_repository.dart';
import 'package:fluxo_go/features/inventory/domain/usecases/obtener_historial_producto.dart';
import 'package:fluxo_go/features/inventory/domain/usecases/registrar_ajuste.dart';
import 'package:fluxo_go/features/inventory/domain/usecases/registrar_devolucion.dart';
import 'package:fluxo_go/features/inventory/domain/usecases/registrar_entrada.dart';
import 'package:fluxo_go/features/inventory/domain/usecases/registrar_salida.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';

/// Datasource de movimientos sobre la única base de datos de la app
/// (`appDatabaseProvider` vive en Ventas para compartir la conexión).
final movimientoDatasourceProvider = Provider<MovimientoLocalDatasource>(
  (ref) => MovimientoLocalDatasource(ref.watch(appDatabaseProvider)),
);

/// Repositorio de movimientos (implementación data).
final movimientoRepositoryProvider = Provider<MovimientoRepository>((ref) {
  return MovimientoRepositoryImpl(ref.watch(movimientoDatasourceProvider));
});

/// Caso de uso: registrar entrada.
final registrarEntradaProvider = Provider<RegistrarEntrada>((ref) {
  return RegistrarEntrada(ref.watch(movimientoRepositoryProvider));
});

/// Caso de uso: registrar salida.
final registrarSalidaProvider = Provider<RegistrarSalida>((ref) {
  return RegistrarSalida(ref.watch(movimientoRepositoryProvider));
});

/// Caso de uso: registrar ajuste a stock absoluto.
final registrarAjusteProvider = Provider<RegistrarAjuste>((ref) {
  return RegistrarAjuste(ref.watch(movimientoRepositoryProvider));
});

/// Caso de uso: registrar devolución.
final registrarDevolucionProvider = Provider<RegistrarDevolucion>((ref) {
  return RegistrarDevolucion(ref.watch(movimientoRepositoryProvider));
});

/// Caso de uso: historial por producto.
final obtenerHistorialProductoProvider = Provider<ObtenerHistorialProducto>(
  (ref) => ObtenerHistorialProducto(ref.watch(movimientoRepositoryProvider)),
);

/// Historial de un producto para la pantalla de inventario.
final historialProductoProvider =
    FutureProvider.family<List<MovimientoStock>, int>((ref, productoId) {
  return ref.watch(obtenerHistorialProductoProvider).call(productoId);
});

/// Movimientos recientes de todo el catálogo.
final movimientosRecientesProvider =
    FutureProvider<List<MovimientoStock>>((ref) {
  return ref.watch(movimientoRepositoryProvider).listarRecientes();
});
