import 'package:equatable/equatable.dart';

/// Entidad de dominio: pago de una venta.
///
/// Un pago representa el abono de un método de pago concreto dentro de una
/// venta. Una venta puede tener varios pagos (método mixto).
///
/// Reglas de dominio:
// 1. `monto`, `montoRecibido` y `vuelto` deben ser >= 0.
// 2. El vuelto se calcula por línea de efectivo:
//    - si `montoRecibido > 0`: `vuelto = montoRecibido - monto`
//    - si `montoRecibido == 0`: `vuelto = 0.0` (no hubo recepción de efectivo)
// 3. `estadoVerificacion`: 'pendiente' | 'verificado' | 'rechazado'.
class PagoVenta extends Equatable {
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

  const PagoVenta({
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
  })  : assert(monto >= 0, 'monto no puede ser negativo'),
        assert(montoRecibido >= 0, 'montoRecibido no puede ser negativo'),
        assert(vuelto >= 0, 'vuelto no puede ser negativo'),
        assert(
          estadoVerificacion == 'pendiente' ||
              estadoVerificacion == 'verificado' ||
              estadoVerificacion == 'rechazado',
          'estadoVerificacion inválido',
        );

  /// Indica si este pago genera vuelto físico (efectivo recibido > monto abonado).
  bool get generaVuelto => montoRecibido > 0 && vuelto > 0;

  /// Indica si el pago requiere referencia (Yape, Plin, Transferencia).
  bool get requiereReferencia =>
      metodoCodigo == 'yape' ||
      metodoCodigo == 'plin' ||
      metodoCodigo == 'transferencia';

  /// Indica si el pago afecta caja física (Efectivo).
  bool get afectaCajaFisica => metodoCodigo == 'efectivo';

  PagoVenta copyWith({
    int? id,
    int? ventaId,
    String? metodoCodigo,
    double? monto,
    double? montoRecibido,
    double? vuelto,
    String? referencia,
    String? comprobanteRuta,
    String? estadoVerificacion,
    DateTime? fecha,
  }) {
    return PagoVenta(
      id: id ?? this.id,
      ventaId: ventaId ?? this.ventaId,
      metodoCodigo: metodoCodigo ?? this.metodoCodigo,
      monto: monto ?? this.monto,
      montoRecibido: montoRecibido ?? this.montoRecibido,
      vuelto: vuelto ?? this.vuelto,
      referencia: referencia ?? this.referencia,
      comprobanteRuta: comprobanteRuta ?? this.comprobanteRuta,
      estadoVerificacion: estadoVerificacion ?? this.estadoVerificacion,
      fecha: fecha ?? this.fecha,
    );
  }

  @override
  List<Object?> get props => [
        id,
        ventaId,
        metodoCodigo,
        monto,
        montoRecibido,
        vuelto,
        referencia,
        comprobanteRuta,
        estadoVerificacion,
        fecha,
      ];
}
