import 'package:equatable/equatable.dart';

/// Entidad de dominio: corte de caja al cerrar un turno.
///
/// Desglosa lo cobrado por método de pago y cuadra el efectivo físico:
/// `saldoEsperado = saldoInicial del turno + totalEfectivo` (sin egresos
/// modelados por ahora) y `diferencia = saldoReal - saldoEsperado`.
class CorteCaja extends Equatable {
  final int? id;
  final int cajaId;
  final DateTime fecha;
  final double totalEfectivo;
  final double totalYape;
  final double totalPlin;
  final double totalTarjeta;
  final double totalTransferencia;
  final double totalFiado;
  final double totalMixto;
  final double saldoEsperado;
  final double saldoReal;
  final double diferencia;
  final String estado; // 'pendiente' | 'cuadrado' | 'desajustado'
  final int usuarioId;

  const CorteCaja({
    this.id,
    required this.cajaId,
    required this.fecha,
    this.totalEfectivo = 0,
    this.totalYape = 0,
    this.totalPlin = 0,
    this.totalTarjeta = 0,
    this.totalTransferencia = 0,
    this.totalFiado = 0,
    this.totalMixto = 0,
    this.saldoEsperado = 0,
    this.saldoReal = 0,
    this.diferencia = 0,
    this.estado = 'pendiente',
    required this.usuarioId,
  });

  bool get estaCuadrado => estado == 'cuadrado';

  @override
  List<Object?> get props => [
        id,
        cajaId,
        fecha,
        totalEfectivo,
        totalYape,
        totalPlin,
        totalTarjeta,
        totalTransferencia,
        totalFiado,
        totalMixto,
        saldoEsperado,
        saldoReal,
        diferencia,
        estado,
        usuarioId,
      ];
}
