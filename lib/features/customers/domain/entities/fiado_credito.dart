import 'package:equatable/equatable.dart';

/// Entidad de dominio: crédito/fiado de un cliente.
///
/// Espejo de la tabla `fiados_creditos`. Se crea al registrar una venta
/// a crédito (fila insertada por el datasource de Ventas) y se salda
/// con abonos (`RegistrarAbono` actualiza montoPagado/saldo/estado y
/// la deuda del cliente en una transacción).
class FiadoCredito extends Equatable {
  final int? id;
  final int clienteId;
  final int? ventaId;
  final double monto;
  final double montoPagado;
  final double saldo;
  final String estado; // 'pendiente' | 'parcial' | 'pagado' | 'anulado'
  final DateTime? fechaVencimiento;
  final String? notas;

  const FiadoCredito({
    this.id,
    required this.clienteId,
    this.ventaId,
    this.monto = 0,
    this.montoPagado = 0,
    this.saldo = 0,
    this.estado = 'pendiente',
    this.fechaVencimiento,
    this.notas,
  });

  bool get estaPagado => estado == 'pagado';
  bool get estaPendiente => estado == 'pendiente' || estado == 'parcial';

  @override
  List<Object?> get props => [
        id,
        clienteId,
        ventaId,
        monto,
        montoPagado,
        saldo,
        estado,
        fechaVencimiento,
        notas,
      ];
}
