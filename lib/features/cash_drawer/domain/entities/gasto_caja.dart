/// Egreso de caja (Fase 2): salida de dinero registrada dentro de un
/// turno (proveedor, pasaje, servicio, retiro del dueño u otro).
class GastoCaja {
  const GastoCaja({
    this.id,
    required this.turnoCajaId,
    required this.monto,
    required this.concepto,
    this.categoria = 'otro',
    this.metodoPagoId,
    this.fecha,
  });

  final int? id;

  /// Turno (caja) al que pertenece el egreso.
  final int turnoCajaId;

  final double monto;
  final String concepto;

  /// proveedor | pasaje | servicio | retiro_dueno | otro
  final String categoria;

  /// Medio de pago del egreso (null = sin clasificar).
  final int? metodoPagoId;

  final DateTime? fecha;
}
