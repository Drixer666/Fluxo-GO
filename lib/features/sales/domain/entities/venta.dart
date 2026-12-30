import 'package:equatable/equatable.dart';
import 'item_venta.dart';
import 'pago_venta.dart';

/// Entidad de dominio: una venta completa.
///
/// Incluye sus ítems y sus pagos (uno o varios, método mixto posible).
/// Es inmutable y no depende de Flutter ni Drift.
///
/// Reglas de negocio (validar en el caso de uso `registrar_venta`, no aquí):
/// - `montoPagado + saldoPendiente == total`
/// - Suma de `pagos[].monto` debe ser coherente con `montoPagado`
/// - Suma de `pagos[].vuelto` es el `vuelto` de la venta
/// - Si `tipo == 'fiado'`, `clienteId` no debe ser nulo y `saldoPendiente > 0`
class Venta extends Equatable {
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
  final String metodoPago; // 'efectivo' | 'yape' | 'plin' | 'tarjeta' | 'transferencia' | 'fiado' | 'mixto'

  // === Campos obligatorios por esquema ===
  final double montoPagado;
  final double saldoPendiente;
  final double vuelto; // suma de vueltos reales de las líneas de pago

  final String estado; // 'completada' | 'anulada'
  final bool sincronizado;
  final DateTime fecha;

  // Traza de anulación (esquema v2). Nulas mientras la venta esté vigente.
  final String? motivoAnulacion;
  final DateTime? fechaAnulacion;
  final int? anuladaPorId;

  final List<ItemVenta> items;
  final List<PagoVenta> pagos;

  const Venta({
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
    this.motivoAnulacion,
    this.fechaAnulacion,
    this.anuladaPorId,
    this.items = const [],
    this.pagos = const [],
  });

  /// La venta fue anulada (se conserva el registro completo).
  bool get estaAnulada => estado == 'anulada';

  /// Suma de montos de todos los pagos registrados.
  double get totalPagos => pagos.fold<double>(0, (prev, p) => prev + p.monto);

  /// Suma de vueltos de todos los pagos registrados.
  double get totalVuelto => pagos.fold<double>(0, (prev, p) => prev + p.vuelto);

  /// Indica si la venta se pagó con varios métodos.
  bool get esMixto => metodoPago == 'mixto';

  /// Indica si aún queda saldo por cobrar.
  bool get tieneSaldoPendiente => saldoPendiente > 0;

  Venta copyWith({
    int? id,
    String? folio,
    String? tipo,
    int? clienteId,
    int? cajaId,
    int? usuarioId,
    double? subtotal,
    double? descuento,
    double? impuesto,
    double? total,
    String? metodoPago,
    double? montoPagado,
    double? saldoPendiente,
    double? vuelto,
    String? estado,
    bool? sincronizado,
    DateTime? fecha,
    String? motivoAnulacion,
    DateTime? fechaAnulacion,
    int? anuladaPorId,
    List<ItemVenta>? items,
    List<PagoVenta>? pagos,
  }) {
    return Venta(
      id: id ?? this.id,
      folio: folio ?? this.folio,
      tipo: tipo ?? this.tipo,
      clienteId: clienteId ?? this.clienteId,
      cajaId: cajaId ?? this.cajaId,
      usuarioId: usuarioId ?? this.usuarioId,
      subtotal: subtotal ?? this.subtotal,
      descuento: descuento ?? this.descuento,
      impuesto: impuesto ?? this.impuesto,
      total: total ?? this.total,
      metodoPago: metodoPago ?? this.metodoPago,
      montoPagado: montoPagado ?? this.montoPagado,
      saldoPendiente: saldoPendiente ?? this.saldoPendiente,
      vuelto: vuelto ?? this.vuelto,
      estado: estado ?? this.estado,
      sincronizado: sincronizado ?? this.sincronizado,
      fecha: fecha ?? this.fecha,
      motivoAnulacion: motivoAnulacion ?? this.motivoAnulacion,
      fechaAnulacion: fechaAnulacion ?? this.fechaAnulacion,
      anuladaPorId: anuladaPorId ?? this.anuladaPorId,
      items: items ?? this.items,
      pagos: pagos ?? this.pagos,
    );
  }

  @override
  List<Object?> get props => [
        id,
        folio,
        tipo,
        clienteId,
        cajaId,
        usuarioId,
        subtotal,
        descuento,
        impuesto,
        total,
        metodoPago,
        montoPagado,
        saldoPendiente,
        vuelto,
        estado,
        sincronizado,
        fecha,
        motivoAnulacion,
        fechaAnulacion,
        anuladaPorId,
        items,
        pagos,
      ];
}
