import 'package:equatable/equatable.dart';

/// Entidad de dominio: movimiento de inventario (tabla `movimientos_stock`).
///
/// `cantidad` es la magnitud aplicada para entrada/salida/devolución/venta,
/// y el delta con signo (nuevo − anterior) para ajustes.
/// `stockAnterior`/`stockNuevo` dejan la trazabilidad completa del cambio.
class MovimientoStock extends Equatable {
  final int? id;
  final int productoId;
  final String tipo; // 'entrada' | 'salida' | 'ajuste' | 'venta' | 'devolucion'
  final int cantidad;
  final int stockAnterior;
  final int stockNuevo;
  final String motivo;
  final int? referenciaId;
  final int usuarioId;
  final DateTime fecha;

  const MovimientoStock({
    this.id,
    required this.productoId,
    required this.tipo,
    required this.cantidad,
    required this.stockAnterior,
    required this.stockNuevo,
    required this.motivo,
    this.referenciaId,
    required this.usuarioId,
    required this.fecha,
  });

  @override
  List<Object?> get props => [
        id,
        productoId,
        tipo,
        cantidad,
        stockAnterior,
        stockNuevo,
        motivo,
        referenciaId,
        usuarioId,
        fecha,
      ];
}
