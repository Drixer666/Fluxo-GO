/// Medio de pago configurable (Fase 2).
///
/// El `codigo` es la clave estable que referencia `pagos_venta`
/// (`efectivo`, `yape`, …); el dueño puede renombrar, activar/desactivar,
/// reordenar y crear medios nuevos desde Ajustes. `grupo` clasifica el
/// medio: efectivo | digital | tarjeta | transferencia | otro.
class MetodoPago {
  const MetodoPago({
    this.id,
    required this.codigo,
    required this.nombre,
    this.grupo = 'otro',
    this.requiereReferencia = false,
    this.afectaCajaFisica = true,
    this.activo = true,
    this.orden = 0,
    this.esPredeterminado = false,
  });

  final int? id;
  final String codigo;
  final String nombre;
  final String grupo;
  final bool requiereReferencia;
  final bool afectaCajaFisica;
  final bool activo;
  final int orden;
  final bool esPredeterminado;

  bool get esEfectivo => codigo == 'efectivo' || grupo == 'efectivo';
}
