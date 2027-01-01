import '../entities/movimiento_stock.dart';

/// Contrato de movimientos de inventario. Sin Flutter ni Drift.
///
/// Cada registro de movimiento actualiza `productos.stockActual` en la
/// misma transacción que inserta la fila en `movimientos_stock`.
abstract class MovimientoRepository {
  /// Entrada de stock: `stockNuevo = stockActual + cantidad`.
  Future<MovimientoStock> registrarEntrada({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
  });

  /// Salida de stock: `stockNuevo = stockActual - cantidad`.
  ///
  /// Se permite que el resultado sea negativo (consistente con el stock
  /// negativo no bloqueante de Ventas); queda trazado en el movimiento.
  Future<MovimientoStock> registrarSalida({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
  });

  /// Ajuste a un stock absoluto: deja `stockActual = nuevoStock`.
  /// `cantidad` del movimiento es el delta (nuevo − anterior).
  Future<MovimientoStock> registrarAjuste({
    required int productoId,
    required double nuevoStock,
    required String motivo,
    required int usuarioId,
  });

  /// Devolución: `stockNuevo = stockActual + cantidad`, con referencia
  /// opcional a la venta/devolución de origen.
  Future<MovimientoStock> registrarDevolucion({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
    int? referenciaId,
  });

  /// Historial de un producto, del más reciente al más antiguo.
  Future<List<MovimientoStock>> historialPorProducto(int productoId);

  /// Movimientos recientes de todo el catálogo (límite por defecto 50).
  Future<List<MovimientoStock>> listarRecientes({int limite = 50});
}
