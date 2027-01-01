import 'package:equatable/equatable.dart';

/// Entidad de dominio: ítem de una venta.
///
/// Es una captura inmutable del producto al momento de cobrar.
/// Nunca pertenece a la base de datos directamente; se mapea desde/hacia
/// `ItemVentaModel` en la capa data.
///
/// `stockNegativo` indica que este ítem dejó al producto en stock < 0.
/// Dispara alerta visual + sonora, pero NO bloquea el cobro.
///
/// Reglas de dominio (validadas en el constructor, sin Flutter ni Drift):
/// - `codigoBarrasSnapshot` es nullable (producto sin código de barras).
/// - `precioUnitario`, `subtotal` y `descuentoLinea` deben ser >= 0.
/// - `cantidad` debe ser > 0.
class ItemVenta extends Equatable {
  final int productoId;
  final String? codigoBarrasSnapshot;
  final String nombreSnapshot;
  final double precioUnitario;
  final double cantidad;
  final double subtotal;
  final double descuentoLinea;
  final bool stockNegativo;

  /// Costo capturado al vender (Fase 4.1); 0 en ítems históricos sin costo.
  final double costoUnitario;

  const ItemVenta({
    required this.productoId,
    this.codigoBarrasSnapshot,
    required this.nombreSnapshot,
    required this.precioUnitario,
    required this.cantidad,
    required this.subtotal,
    required this.descuentoLinea,
    this.stockNegativo = false,
    this.costoUnitario = 0,
  }) : assert(precioUnitario >= 0, 'precioUnitario no puede ser negativo'),
       assert(subtotal >= 0, 'subtotal no puede ser negativo'),
       assert(descuentoLinea >= 0, 'descuentoLinea no puede ser negativo'),
       assert(cantidad > 0, 'cantidad debe ser mayor a 0');

  double get totalLinea => subtotal - descuentoLinea;

  ItemVenta copyWith({
    int? productoId,
    String? codigoBarrasSnapshot,
    String? nombreSnapshot,
    double? precioUnitario,
    double? cantidad,
    double? subtotal,
    double? descuentoLinea,
    bool? stockNegativo,
    double? costoUnitario,
  }) {
    return ItemVenta(
      productoId: productoId ?? this.productoId,
      codigoBarrasSnapshot: codigoBarrasSnapshot ?? this.codigoBarrasSnapshot,
      nombreSnapshot: nombreSnapshot ?? this.nombreSnapshot,
      precioUnitario: precioUnitario ?? this.precioUnitario,
      cantidad: cantidad ?? this.cantidad,
      subtotal: subtotal ?? this.subtotal,
      descuentoLinea: descuentoLinea ?? this.descuentoLinea,
      stockNegativo: stockNegativo ?? this.stockNegativo,
      costoUnitario: costoUnitario ?? this.costoUnitario,
    );
  }

  @override
  List<Object?> get props => [
    productoId,
    codigoBarrasSnapshot,
    nombreSnapshot,
    precioUnitario,
    cantidad,
    subtotal,
    descuentoLinea,
    stockNegativo,
    costoUnitario,
  ];
}
