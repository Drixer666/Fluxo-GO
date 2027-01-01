import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/features/products/data/datasources/producto_local_datasource.dart';
import 'package:fluxo_go/features/products/data/repositories/producto_repository_impl.dart';
import 'package:fluxo_go/features/products/domain/entities/categoria.dart';
import 'package:fluxo_go/features/products/domain/entities/producto.dart';
import 'package:fluxo_go/features/products/domain/repositories/producto_repository.dart';
import 'package:fluxo_go/features/products/domain/usecases/actualizar_producto.dart';
import 'package:fluxo_go/features/products/domain/usecases/buscar_productos.dart';
import 'package:fluxo_go/features/products/domain/usecases/crear_producto.dart';
import 'package:fluxo_go/features/products/domain/usecases/listar_productos.dart';
import 'package:fluxo_go/features/products/domain/usecases/obtener_producto_por_codigo.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';

/// Datasource local del catálogo sobre la misma [AppDatabase] de la app.
///
/// Se reutiliza `appDatabaseProvider` de Ventas para garantizar una única
/// conexión abierta a `fluxo_go.db` en toda la aplicación.
final productoDatasourceProvider = Provider<ProductoLocalDatasource>((ref) {
  return ProductoLocalDatasource(ref.watch(appDatabaseProvider));
});

/// Repositorio del catálogo (implementación data).
final productoRepositoryProvider = Provider<ProductoRepository>((ref) {
  return ProductoRepositoryImpl(ref.watch(productoDatasourceProvider));
});

/// Caso de uso: crear producto.
final crearProductoProvider = Provider<CrearProducto>((ref) {
  return CrearProducto(ref.watch(productoRepositoryProvider));
});

/// Caso de uso: actualizar producto.
final actualizarProductoProvider = Provider<ActualizarProducto>((ref) {
  return ActualizarProducto(ref.watch(productoRepositoryProvider));
});

/// Caso de uso: listar productos.
final listarProductosProvider = Provider<ListarProductos>((ref) {
  return ListarProductos(ref.watch(productoRepositoryProvider));
});

/// Caso de uso: obtener producto por código exacto (HID/cámara).
final obtenerProductoPorCodigoProvider = Provider<ObtenerProductoPorCodigo>((
  ref,
) {
  return ObtenerProductoPorCodigo(ref.watch(productoRepositoryProvider));
});

/// Caso de uso: buscar productos por SKU/código o nombre.
final buscarProductosProvider = Provider<BuscarProductos>((ref) {
  return BuscarProductos(ref.watch(productoRepositoryProvider));
});

/// Catálogo activo para selección rápida en el POS.
final catalogoProductosProvider = FutureProvider<List<Producto>>((ref) {
  return ref.watch(listarProductosProvider).call(soloActivos: true);
});

/// Búsqueda reactiva por texto (SKU/código o nombre) para el POS.
final busquedaProductosProvider = FutureProvider.family<List<Producto>, String>(
  (ref, query) {
    return ref.watch(buscarProductosProvider).call(query);
  },
);

/// Categorías ordenadas para los chips del POS (Fase 3.2).
final categoriasProvider = FutureProvider<List<Categoria>>((ref) {
  return ref.watch(productoDatasourceProvider).listarCategorias();
});
