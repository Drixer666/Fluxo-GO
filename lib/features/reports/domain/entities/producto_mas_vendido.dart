import 'package:equatable/equatable.dart';

/// Producto agregado dentro del top de ventas de un período.
///
/// Se agrega por `productoId` a partir de `items_venta` de las ventas
/// **vigentes** del día (las anuladas no cuentan). `nombre` es el
/// snapshot del ítem (lo que se vendió, no lo que diga el catálogo
/// hoy).
class ProductoMasVendido extends Equatable {
  final int productoId;
  final String nombre;
  final double cantidad;
  final double total;

  /// Σ cantidad × costo_unitario (Fase 4.1).
  final double costoTotal;

  const ProductoMasVendido({
    required this.productoId,
    required this.nombre,
    required this.cantidad,
    required this.total,
    this.costoTotal = 0,
  });

  /// Margen aproximado del producto en el período.
  double get margen => total - costoTotal;

  @override
  List<Object?> get props => [productoId, nombre, cantidad, total, costoTotal];
}
