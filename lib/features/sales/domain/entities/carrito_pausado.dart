/// Venta en espera (Fase 3.3): carrito pausado con nota opcional.
/// Los ítems se serializan a JSON (`items_json`) con producto y cantidad.
class CarritoPausadoItem {
  const CarritoPausadoItem({required this.productoId, required this.cantidad});

  final int productoId;
  final double cantidad;

  Map<String, Object?> toJson() => {
    'productoId': productoId,
    'cantidad': cantidad,
  };

  factory CarritoPausadoItem.fromJson(Map<String, dynamic> json) {
    return CarritoPausadoItem(
      productoId: (json['productoId'] as num).toInt(),
      cantidad: (json['cantidad'] as num).toDouble(),
    );
  }
}

class CarritoPausado {
  const CarritoPausado({
    required this.id,
    this.etiqueta,
    required this.fecha,
    required this.items,
  });

  /// UUID generado en la app (PK texto local y remota).
  final String id;

  /// Nota opcional (ej. «Mesa 2», «Cliente regresa»).
  final String? etiqueta;

  final DateTime fecha;
  final List<CarritoPausadoItem> items;

  int get numItems => items.length;
}
