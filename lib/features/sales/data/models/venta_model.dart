import '../../domain/entities/venta.dart';
import '../../domain/entities/item_venta.dart';
import '../../domain/entities/pago_venta.dart';

/// Modelo de datos para la tabla `ventas` de Drift.
///
/// Clase Dart pura, sin anotaciones de Drift ni imports de Flutter/Drift,
/// para no interferir con la generación de código de `build_runner` sobre
/// `app_database.dart`. Se encarga del mapeo bidireccional entre:
/// - Entidad de dominio `Venta`
/// - Fila de Drift (Map<String, dynamic>)
/// - JSON (para posible serialización futura)
///
/// Los ítems y pagos de la venta se mapean por separado mediante
/// `ItemVentaModel` y `PagoVentaModel`. Aquí solo se manejan los campos
/// simples de la tabla `ventas`; los listas de ítems/pagos se inicializan
/// vacías en `toEntity()` y deben asignarse después por el llamador.
class VentaModel {
  final int? id;
  final String folio;
  final String tipo; // 'venta' | 'fiado'
  final int? clienteId;
  final int cajaId;
  final int usuarioId;
  final double subtotal;
  final double descuento;
  final double impuesto;
  final double total;
  final String metodoPago;
  final double montoPagado;
  final double saldoPendiente;
  final double vuelto;
  final String estado; // 'completada' | 'anulada'
  final bool sincronizado;
  final DateTime fecha;

  const VentaModel({
    this.id,
    required this.folio,
    required this.tipo,
    this.clienteId,
    required this.cajaId,
    required this.usuarioId,
    required this.subtotal,
    required this.descuento,
    required this.impuesto,
    required this.total,
    required this.metodoPago,
    required this.montoPagado,
    required this.saldoPendiente,
    required this.vuelto,
    required this.estado,
    required this.sincronizado,
    required this.fecha,
  });

  // =============================================================================
  // MAPEO DOMINIO <-> MODELO
  // =============================================================================

  /// Crea un modelo a partir de la entidad de dominio.
  /// Los ítems y pagos no se incluyen aquí; se manejan por separado.
  factory VentaModel.fromEntity(Venta entity) {
    return VentaModel(
      id: entity.id,
      folio: entity.folio,
      tipo: entity.tipo,
      clienteId: entity.clienteId,
      cajaId: entity.cajaId,
      usuarioId: entity.usuarioId,
      subtotal: entity.subtotal,
      descuento: entity.descuento,
      impuesto: entity.impuesto,
      total: entity.total,
      metodoPago: entity.metodoPago,
      montoPagado: entity.montoPagado,
      saldoPendiente: entity.saldoPendiente,
      vuelto: entity.vuelto,
      estado: entity.estado,
      sincronizado: entity.sincronizado,
      fecha: entity.fecha,
    );
  }

  /// Convierte este modelo a la entidad de dominio.
  /// Los ítems y pagos se inicializan vacíos; deben asignarse después.
  Venta toEntity() {
    return Venta(
      id: id,
      folio: folio,
      tipo: tipo,
      clienteId: clienteId,
      cajaId: cajaId,
      usuarioId: usuarioId,
      subtotal: subtotal,
      descuento: descuento,
      impuesto: impuesto,
      total: total,
      metodoPago: metodoPago,
      montoPagado: montoPagado,
      saldoPendiente: saldoPendiente,
      vuelto: vuelto,
      estado: estado,
      sincronizado: sincronizado,
      fecha: fecha,
      items: const [],
      pagos: const [],
    );
  }

  /// Crea un modelo con ítems y pagos incluidos a partir de la entidad.
  /// Útil cuando se necesita la entidad completa para persistencia o consulta.
  Venta toEntityComplete({
    required List<ItemVenta> items,
    required List<PagoVenta> pagos,
  }) {
    return Venta(
      id: id,
      folio: folio,
      tipo: tipo,
      clienteId: clienteId,
      cajaId: cajaId,
      usuarioId: usuarioId,
      subtotal: subtotal,
      descuento: descuento,
      impuesto: impuesto,
      total: total,
      metodoPago: metodoPago,
      montoPagado: montoPagado,
      saldoPendiente: saldoPendiente,
      vuelto: vuelto,
      estado: estado,
      sincronizado: sincronizado,
      fecha: fecha,
      items: items,
      pagos: pagos,
    );
  }

  // =============================================================================
  // MAPEO DRIFT ROW <-> MODELO
  // =============================================================================

  /// Crea un modelo a partir de una fila leída de Drift (Map<String, dynamic>).
  /// Los nombres de clave coinciden con las columnas de la tabla `ventas`.
  factory VentaModel.fromDriftMap(Map<String, dynamic> row) {
    return VentaModel(
      id: row['id'] as int?,
      folio: row['folio'] as String,
      tipo: row['tipo'] as String,
      clienteId: row['cliente_id'] as int?,
      cajaId: row['caja_id'] as int,
      usuarioId: row['usuario_id'] as int,
      subtotal: (row['subtotal'] as num).toDouble(),
      descuento: (row['descuento'] as num).toDouble(),
      impuesto: (row['impuesto'] as num).toDouble(),
      total: (row['total'] as num).toDouble(),
      metodoPago: row['metodo_pago'] as String,
      montoPagado: (row['monto_pagado'] as num).toDouble(),
      saldoPendiente: (row['saldo_pendiente'] as num).toDouble(),
      vuelto: (row['vuelto'] as num).toDouble(),
      estado: row['estado'] as String,
      sincronizado: (row['sincronizado'] as int) == 1,
      fecha: DateTime.parse(row['fecha'] as String),
    );
  }

  /// Convierte este modelo a un Map listo para usar en consultas Drift
  /// (por ejemplo, con `customSelect` o `update`/`insert` via query executor).
  Map<String, dynamic> toDriftMap() {
    return {
      if (id != null) 'id': id,
      'folio': folio,
      'tipo': tipo,
      if (clienteId != null) 'cliente_id': clienteId,
      'caja_id': cajaId,
      'usuario_id': usuarioId,
      'subtotal': subtotal,
      'descuento': descuento,
      'impuesto': impuesto,
      'total': total,
      'metodo_pago': metodoPago,
      'monto_pagado': montoPagado,
      'saldo_pendiente': saldoPendiente,
      'vuelto': vuelto,
      'estado': estado,
      'sincronizado': sincronizado ? 1 : 0,
      'fecha': fecha.toIso8601String(),
    };
  }

  // =============================================================================
  // JSON (opcional, para serialización futura)
  // =============================================================================

  /// Convierte este modelo a JSON.
  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'folio': folio,
      'tipo': tipo,
      if (clienteId != null) 'cliente_id': clienteId,
      'caja_id': cajaId,
      'usuario_id': usuarioId,
      'subtotal': subtotal,
      'descuento': descuento,
      'impuesto': impuesto,
      'total': total,
      'metodo_pago': metodoPago,
      'monto_pagado': montoPagado,
      'saldo_pendiente': saldoPendiente,
      'vuelto': vuelto,
      'estado': estado,
      'sincronizado': sincronizado,
      'fecha': fecha.toIso8601String(),
    };
  }

  /// Crea un modelo a partir de JSON.
  factory VentaModel.fromJson(Map<String, dynamic> json) {
    return VentaModel(
      id: json['id'] as int?,
      folio: json['folio'] as String,
      tipo: json['tipo'] as String,
      clienteId: json['cliente_id'] as int?,
      cajaId: json['caja_id'] as int,
      usuarioId: json['usuario_id'] as int,
      subtotal: (json['subtotal'] as num).toDouble(),
      descuento: (json['descuento'] as num).toDouble(),
      impuesto: (json['impuesto'] as num).toDouble(),
      total: (json['total'] as num).toDouble(),
      metodoPago: json['metodo_pago'] as String,
      montoPagado: (json['monto_pagado'] as num).toDouble(),
      saldoPendiente: (json['saldo_pendiente'] as num).toDouble(),
      vuelto: (json['vuelto'] as num).toDouble(),
      estado: json['estado'] as String,
      sincronizado: (json['sincronizado'] as bool?) ?? false,
      fecha: DateTime.parse(json['fecha'] as String),
    );
  }

  @override
  String toString() {
    return 'VentaModel(id: $id, folio: $folio, tipo: $tipo, total: $total, '
        'metodoPago: $metodoPago, estado: $estado)';
  }
}
