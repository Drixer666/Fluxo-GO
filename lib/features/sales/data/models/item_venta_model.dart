import '../../domain/entities/item_venta.dart';

/// Modelo de datos para la tabla `items_venta` de Drift.
///
/// Clase Dart pura, sin anotaciones de Drift ni imports de Flutter/Drift,
/// para no interferir con la generación de código de `build_runner` sobre
/// `app_database.dart`. Se encarga del mapeo bidireccional entre:
/// - Entidad de dominio `ItemVenta`
/// - Fila de Drift (Map<String, dynamic>)
/// - JSON (para posible serialización futura)
///
/// `codigoBarrasSnapshot` es nullable en dominio y se persiste como '' (vacío)
/// cuando es null, para no romper la columna NOT NULL de Drift.
class ItemVentaModel {
  final int? id;
  final int ventaId;
  final int productoId;
  final String codigoBarrasSnapshot;
  final String nombreSnapshot;
  final double precioUnitario;
  final double cantidad;
  final double subtotal;
  final double descuentoLinea;
  final bool stockNegativo;
  final double costoUnitario;

  const ItemVentaModel({
    this.id,
    required this.ventaId,
    required this.productoId,
    required this.codigoBarrasSnapshot,
    required this.nombreSnapshot,
    required this.precioUnitario,
    required this.cantidad,
    required this.subtotal,
    required this.descuentoLinea,
    required this.stockNegativo,
    this.costoUnitario = 0,
  });

  // =============================================================================
  // MAPEO DOMINIO <-> MODELO
  // =============================================================================

  /// Crea un modelo a partir de la entidad de dominio y el id de venta padre.
  /// `codigoBarrasSnapshot` null se normaliza a '' para persistencia en Drift.
  factory ItemVentaModel.fromEntity(ItemVenta entity, int ventaId) {
    return ItemVentaModel(
      ventaId: ventaId,
      productoId: entity.productoId,
      codigoBarrasSnapshot: entity.codigoBarrasSnapshot ?? '',
      nombreSnapshot: entity.nombreSnapshot,
      precioUnitario: entity.precioUnitario,
      cantidad: entity.cantidad,
      subtotal: entity.subtotal,
      descuentoLinea: entity.descuentoLinea,
      stockNegativo: entity.stockNegativo,
      costoUnitario: entity.costoUnitario,
    );
  }

  /// Convierte este modelo a la entidad de dominio.
  /// `codigoBarrasSnapshot` vacío se devuelve como null en dominio.
  ItemVenta toEntity() {
    return ItemVenta(
      productoId: productoId,
      codigoBarrasSnapshot: codigoBarrasSnapshot.isEmpty
          ? null
          : codigoBarrasSnapshot,
      nombreSnapshot: nombreSnapshot,
      precioUnitario: precioUnitario,
      cantidad: cantidad,
      subtotal: subtotal,
      descuentoLinea: descuentoLinea,
      stockNegativo: stockNegativo,
      costoUnitario: costoUnitario,
    );
  }

  // =============================================================================
  // MAPEO DRIFT ROW <-> MODELO
  // =============================================================================

  /// Crea un modelo a partir de una fila leída de Drift (Map<String, dynamic>).
  /// Los nombres de clave coinciden con las columnas de la tabla `items_venta`.
  factory ItemVentaModel.fromDriftMap(Map<String, dynamic> row) {
    return ItemVentaModel(
      id: row['id'] as int?,
      ventaId: row['venta_id'] as int,
      productoId: row['producto_id'] as int,
      codigoBarrasSnapshot: (row['codigo_barras_snapshot'] as String? ?? ''),
      nombreSnapshot: row['nombre_snapshot'] as String,
      precioUnitario: (row['precio_unitario'] as num).toDouble(),
      cantidad: (row['cantidad'] as num).toDouble(),
      subtotal: (row['subtotal'] as num).toDouble(),
      descuentoLinea: (row['descuento_linea'] as num).toDouble(),
      stockNegativo: (row['stock_negativo'] as int) == 1,
      costoUnitario: (row['costo_unitario'] as num?)?.toDouble() ?? 0,
    );
  }

  /// Convierte este modelo a un Map listo para usar en consultas Drift
  /// (por ejemplo, con `customSelect` o `update`/`insert` via query executor).
  Map<String, dynamic> toDriftMap() {
    return {
      if (id != null) 'id': id,
      'venta_id': ventaId,
      'producto_id': productoId,
      'codigo_barras_snapshot': codigoBarrasSnapshot,
      'nombre_snapshot': nombreSnapshot,
      'precio_unitario': precioUnitario,
      'cantidad': cantidad,
      'subtotal': subtotal,
      'descuento_linea': descuentoLinea,
      'stock_negativo': stockNegativo ? 1 : 0,
      'costo_unitario': costoUnitario,
    };
  }

  // =============================================================================
  // JSON (opcional, para serialización futura)
  // =============================================================================

  /// Convierte este modelo a JSON.
  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'venta_id': ventaId,
      'producto_id': productoId,
      'codigo_barras_snapshot': codigoBarrasSnapshot,
      'nombre_snapshot': nombreSnapshot,
      'precio_unitario': precioUnitario,
      'cantidad': cantidad,
      'subtotal': subtotal,
      'descuento_linea': descuentoLinea,
      'stock_negativo': stockNegativo,
      'costo_unitario': costoUnitario,
    };
  }

  /// Crea un modelo a partir de JSON.
  factory ItemVentaModel.fromJson(Map<String, dynamic> json) {
    return ItemVentaModel(
      id: json['id'] as int?,
      ventaId: json['venta_id'] as int,
      productoId: json['producto_id'] as int,
      codigoBarrasSnapshot: (json['codigo_barras_snapshot'] as String? ?? ''),
      nombreSnapshot: json['nombre_snapshot'] as String,
      precioUnitario: (json['precio_unitario'] as num).toDouble(),
      cantidad: (json['cantidad'] as num).toDouble(),
      subtotal: (json['subtotal'] as num).toDouble(),
      descuentoLinea: (json['descuento_linea'] as num).toDouble(),
      stockNegativo: (json['stock_negativo'] as num?)?.toInt() == 1,
      costoUnitario: (json['costo_unitario'] as num?)?.toDouble() ?? 0,
    );
  }

  @override
  String toString() {
    return 'ItemVentaModel(id: $id, ventaId: $ventaId, productoId: $productoId, '
        'nombreSnapshot: $nombreSnapshot, cantidad: $cantidad, '
        'stockNegativo: $stockNegativo)';
  }
}
