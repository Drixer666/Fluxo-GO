import 'package:drift/drift.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/inventory/domain/entities/movimiento_stock.dart';

/// Implementación local (Drift) de movimientos de inventario.
///
/// Cada movimiento actualiza `productos.stockActual` y deja su fila en
/// `movimientos_stock` dentro de la misma transacción.
class MovimientoLocalDatasource {
  final db.AppDatabase _database;

  MovimientoLocalDatasource(this._database);

  Future<MovimientoStock> registrarEntrada({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
  }) {
    return _aplicar(
      productoId: productoId,
      tipo: 'entrada',
      calcularNuevo: (actual) => actual + cantidad,
      calcularCantidad: (_, __) => cantidad,
      motivo: motivo,
      usuarioId: usuarioId,
    );
  }

  Future<MovimientoStock> registrarSalida({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
  }) {
    return _aplicar(
      productoId: productoId,
      tipo: 'salida',
      calcularNuevo: (actual) => actual - cantidad,
      calcularCantidad: (_, __) => cantidad,
      motivo: motivo,
      usuarioId: usuarioId,
    );
  }

  Future<MovimientoStock> registrarAjuste({
    required int productoId,
    required double nuevoStock,
    required String motivo,
    required int usuarioId,
  }) {
    return _aplicar(
      productoId: productoId,
      tipo: 'ajuste',
      calcularNuevo: (_) => nuevoStock,
      calcularCantidad: (actual, nuevo) => nuevo - actual,
      motivo: motivo,
      usuarioId: usuarioId,
    );
  }

  Future<MovimientoStock> registrarDevolucion({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
    int? referenciaId,
  }) {
    return _aplicar(
      productoId: productoId,
      tipo: 'devolucion',
      calcularNuevo: (actual) => actual + cantidad,
      calcularCantidad: (_, __) => cantidad,
      motivo: motivo,
      usuarioId: usuarioId,
      referenciaId: referenciaId,
    );
  }

  /// Historial de un producto, del más reciente al más antiguo.
  Future<List<MovimientoStock>> historialPorProducto(int productoId) async {
    final rows = await (_database.select(_database.movimientosStock)
          ..where((t) => t.productoId.equals(productoId)))
        .get();
    final movimientos = rows.map(_toEntity).toList();
    movimientos.sort(_compararRecientePrimero);
    return movimientos;
  }

  /// Movimientos recientes de todo el catálogo.
  Future<List<MovimientoStock>> listarRecientes({int limite = 50}) async {
    if (limite <= 0) return const [];
    final rows = await _database.select(_database.movimientosStock).get();
    final movimientos = rows.map(_toEntity).toList();
    movimientos.sort(_compararRecientePrimero);
    return movimientos.take(limite).toList();
  }

  Future<MovimientoStock> _aplicar({
    required int productoId,
    required String tipo,
    required double Function(double actual) calcularNuevo,
    required double Function(double actual, double nuevo) calcularCantidad,
    required String motivo,
    required int usuarioId,
    int? referenciaId,
  }) async {
    late MovimientoStock resultado;
    await _database.transaction(() async {
      final producto =
          await (_database.select(_database.productos)
                ..where((t) => t.id.equals(productoId)))
              .getSingleOrNull();
      if (producto == null) {
        throw DatabaseException('Producto no encontrado: id=$productoId');
      }

      final stockAnterior = producto.stockActual;
      final stockNuevo = calcularNuevo(stockAnterior);
      final cantidad = calcularCantidad(stockAnterior, stockNuevo);
      if (tipo == 'ajuste' && cantidad == 0) {
        throw ValidationException(
          'El ajuste no cambia el stock (ya está en $stockAnterior)',
        );
      }

      await (_database.update(_database.productos)
            ..where((t) => t.id.equals(productoId)))
          .write(
        db.ProductosCompanion(
          stockActual: Value(stockNuevo),
          version: Value(producto.version + 1),
          updatedAt: Value(DateTime.now()),
        ),
      );

      final movimientoId =
          await _database.into(_database.movimientosStock).insert(
                db.MovimientosStockCompanion(
                  productoId: Value(productoId),
                  tipo: Value(tipo),
                  cantidad: Value(cantidad),
                  stockAnterior: Value(stockAnterior),
                  stockNuevo: Value(stockNuevo),
                  motivo: Value(motivo),
                  referenciaId: Value(referenciaId),
                  usuarioId: Value(usuarioId),
                  fecha: Value(DateTime.now()),
                ),
              );

      final row = await (_database.select(_database.movimientosStock)
            ..where((t) => t.id.equals(movimientoId)))
          .getSingleOrNull();
      if (row == null) {
        throw DatabaseException('No se pudo obtener el movimiento creado');
      }
      resultado = _toEntity(row);
    });
    return resultado;
  }

  int _compararRecientePrimero(MovimientoStock a, MovimientoStock b) {
    final porFecha = b.fecha.compareTo(a.fecha);
    if (porFecha != 0) return porFecha;
    return (b.id ?? 0).compareTo(a.id ?? 0);
  }

  MovimientoStock _toEntity(db.MovimientosStockData row) {
    return MovimientoStock(
      id: row.id,
      productoId: row.productoId,
      tipo: row.tipo,
      cantidad: row.cantidad,
      stockAnterior: row.stockAnterior,
      stockNuevo: row.stockNuevo,
      motivo: row.motivo,
      referenciaId: row.referenciaId,
      usuarioId: row.usuarioId,
      fecha: row.fecha,
    );
  }
}
