import 'package:equatable/equatable.dart';

/// Comparativa apertura/cierre de una caja dentro del día del reporte.
///
/// **Descontando ventas anuladas**: `ventasEfectivo` y `saldoEsperado`
/// se recalculan desde los pagos de las ventas vigentes del turno
/// (misma convención que el corte: efectivo = pagos con
/// `metodoCodigo == 'efectivo'`). Si existe corte, `saldoReal`,
/// `diferencia` y `corteEstado` provienen de él; `diferencia` se
/// recalcula como `saldoReal - saldoEsperado` (vista ajustada por
/// anulaciones posteriores al cierre). Sin corte (turno abierto),
/// `saldoReal`/`diferencia`/`corteEstado` son `null`.
class ResumenCajaDia extends Equatable {
  final int cajaId;
  final String nombre;
  final String estado; // 'abierta' | 'cerrada'
  final double saldoInicial;

  /// Ventas al efectivo de este turno, descontando anuladas.
  final double ventasEfectivo;

  /// saldoInicial + ventasEfectivo − egresosEfectivo (esperado ajustado).
  final double saldoEsperado;

  /// Egresos pagados en efectivo del turno dentro del período.
  final double totalGastosEfectivo;

  /// Saldo real contado (del corte; null si el turno sigue abierto).
  final double? saldoReal;

  /// saldoReal - saldoEsperado (null si no hay corte).
  final double? diferencia;

  /// Estado del corte histórico ('cuadrado' | 'desajustado'; null).
  final String? corteEstado;

  final DateTime? fechaCierre;

  const ResumenCajaDia({
    required this.cajaId,
    required this.nombre,
    required this.estado,
    required this.saldoInicial,
    required this.ventasEfectivo,
    required this.saldoEsperado,
    this.totalGastosEfectivo = 0,
    this.saldoReal,
    this.diferencia,
    this.corteEstado,
    this.fechaCierre,
  });

  bool get tieneCorte => saldoReal != null;

  @override
  List<Object?> get props => [
    cajaId,
    nombre,
    estado,
    saldoInicial,
    ventasEfectivo,
    saldoEsperado,
    totalGastosEfectivo,
    saldoReal,
    diferencia,
    corteEstado,
    fechaCierre,
  ];
}
