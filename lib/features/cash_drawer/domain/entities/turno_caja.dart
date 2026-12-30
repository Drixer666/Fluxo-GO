import 'package:equatable/equatable.dart';

/// Entidad de dominio: turno de caja (fila de la tabla `cajas`).
///
/// Un turno abierto es el `cajaId` que consumen las ventas del POS.
/// Solo puede haber un turno `abierta` a la vez (validado al abrir).
class TurnoCaja extends Equatable {
  final int? id;
  final String nombre;
  final String estado; // 'abierta' | 'cerrada'
  final double saldoInicial;
  final double saldoActual;
  final int usuarioId;
  final DateTime? fechaApertura;
  final DateTime? fechaCierre;

  const TurnoCaja({
    this.id,
    required this.nombre,
    this.estado = 'abierta',
    this.saldoInicial = 0,
    this.saldoActual = 0,
    required this.usuarioId,
    this.fechaApertura,
    this.fechaCierre,
  });

  bool get estaAbierta => estado == 'abierta';

  TurnoCaja copyWith({
    int? id,
    String? nombre,
    String? estado,
    double? saldoInicial,
    double? saldoActual,
    int? usuarioId,
    DateTime? fechaApertura,
    DateTime? fechaCierre,
  }) {
    return TurnoCaja(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      estado: estado ?? this.estado,
      saldoInicial: saldoInicial ?? this.saldoInicial,
      saldoActual: saldoActual ?? this.saldoActual,
      usuarioId: usuarioId ?? this.usuarioId,
      fechaApertura: fechaApertura ?? this.fechaApertura,
      fechaCierre: fechaCierre ?? this.fechaCierre,
    );
  }

  @override
  List<Object?> get props => [
        id,
        nombre,
        estado,
        saldoInicial,
        saldoActual,
        usuarioId,
        fechaApertura,
        fechaCierre,
      ];
}
