import '../../domain/entities/pago_venta.dart';

/// Modelo de datos para la tabla `pagos_venta` de Drift.
///
/// Clase Dart pura, sin anotaciones de Drift ni imports de Flutter/Drift,
/// para no interferir con la generación de código de `build_runner` sobre
/// `app_database.dart`. Se encarga del mapeo bidireccional entre:
/// - Entidad de dominio `PagoVenta`
/// - Fila de Drift (Map<String, dynamic>)
/// - JSON (para posible serialización futura)
class PagoVentaModel {
  final int? id;
  final int ventaId;
  final String metodoCodigo; // referencia a MetodosPago.codigo
  final double monto; // monto abonado con este método
  final double montoRecibido; // efectivo recibido físicamente (0 si no aplica)
  final double vuelto; // vuelto real por línea de efectivo
  final String? referencia; // transacción Yape/Plin/Transferencia, etc.
  final String? comprobanteRuta; // ruta local del comprobante (foto/PDF)
  final String estadoVerificacion; // pendiente | verificado | rechazado
  final DateTime fecha;

  const PagoVentaModel({
    this.id,
    required this.ventaId,
    required this.metodoCodigo,
    required this.monto,
    required this.montoRecibido,
    required this.vuelto,
    this.referencia,
    this.comprobanteRuta,
    required this.estadoVerificacion,
    required this.fecha,
  });

  // =============================================================================
  // MAPEO DOMINIO <-> MODELO
  // =============================================================================

  /// Crea un modelo a partir de la entidad de dominio.
  factory PagoVentaModel.fromEntity(PagoVenta entity) {
    return PagoVentaModel(
      id: entity.id,
      ventaId: entity.ventaId,
      metodoCodigo: entity.metodoCodigo,
      monto: entity.monto,
      montoRecibido: entity.montoRecibido,
      vuelto: entity.vuelto,
      referencia: entity.referencia,
      comprobanteRuta: entity.comprobanteRuta,
      estadoVerificacion: entity.estadoVerificacion,
      fecha: entity.fecha,
    );
  }

  /// Convierte este modelo a la entidad de dominio.
  PagoVenta toEntity() {
    return PagoVenta(
      id: id,
      ventaId: ventaId,
      metodoCodigo: metodoCodigo,
      monto: monto,
      montoRecibido: montoRecibido,
      vuelto: vuelto,
      referencia: referencia,
      comprobanteRuta: comprobanteRuta,
      estadoVerificacion: estadoVerificacion,
      fecha: fecha,
    );
  }

  // =============================================================================
  // MAPEO DRIFT ROW <-> MODELO
  // =============================================================================

  /// Crea un modelo a partir de una fila leída de Drift (Map<String, dynamic>).
  /// Los nombres de clave coinciden con las columnas de la tabla `pagos_venta`.
  factory PagoVentaModel.fromDriftMap(Map<String, dynamic> row) {
    return PagoVentaModel(
      id: row['id'] as int?,
      ventaId: row['venta_id'] as int,
      metodoCodigo: row['metodo_codigo'] as String,
      monto: (row['monto'] as num).toDouble(),
      montoRecibido: (row['monto_recibido'] as num).toDouble(),
      vuelto: (row['vuelto'] as num).toDouble(),
      referencia: row['referencia'] as String?,
      comprobanteRuta: row['comprobante_ruta'] as String?,
      estadoVerificacion: row['estado_verificacion'] as String,
      fecha: DateTime.parse(row['fecha'] as String),
    );
  }

  /// Convierte este modelo a un Map listo para usar en consultas Drift
  /// (por ejemplo, con `customSelect` o `update`/`insert` via query executor).
  Map<String, dynamic> toDriftMap() {
    return {
      if (id != null) 'id': id,
      'venta_id': ventaId,
      'metodo_codigo': metodoCodigo,
      'monto': monto,
      'monto_recibido': montoRecibido,
      'vuelto': vuelto,
      if (referencia != null) 'referencia': referencia,
      if (comprobanteRuta != null) 'comprobante_ruta': comprobanteRuta,
      'estado_verificacion': estadoVerificacion,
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
      'venta_id': ventaId,
      'metodo_codigo': metodoCodigo,
      'monto': monto,
      'monto_recibido': montoRecibido,
      'vuelto': vuelto,
      if (referencia != null) 'referencia': referencia,
      if (comprobanteRuta != null) 'comprobante_ruta': comprobanteRuta,
      'estado_verificacion': estadoVerificacion,
      'fecha': fecha.toIso8601String(),
    };
  }

  /// Crea un modelo a partir de JSON.
  factory PagoVentaModel.fromJson(Map<String, dynamic> json) {
    return PagoVentaModel(
      id: json['id'] as int?,
      ventaId: json['venta_id'] as int,
      metodoCodigo: json['metodo_codigo'] as String,
      monto: (json['monto'] as num).toDouble(),
      montoRecibido: (json['monto_recibido'] as num).toDouble(),
      vuelto: (json['vuelto'] as num).toDouble(),
      referencia: json['referencia'] as String?,
      comprobanteRuta: json['comprobante_ruta'] as String?,
      estadoVerificacion: json['estado_verificacion'] as String,
      fecha: DateTime.parse(json['fecha'] as String),
    );
  }

  @override
  String toString() {
    return 'PagoVentaModel(id: $id, ventaId: $ventaId, metodoCodigo: $metodoCodigo, '
        'monto: $monto, estadoVerificacion: $estadoVerificacion)';
  }
}
