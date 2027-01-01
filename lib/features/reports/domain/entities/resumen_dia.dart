import 'package:equatable/equatable.dart';

import 'producto_mas_vendido.dart';
import 'resumen_caja_dia.dart';

/// Total de un método de pago dentro del período.
class MetodoTotal extends Equatable {
  final String codigo; // 'efectivo' | 'yape' | ... | 'mixto'
  final double monto;

  const MetodoTotal({required this.codigo, required this.monto});

  @override
  List<Object?> get props => [codigo, monto];
}

/// Resumen agregado de un día para el tablero de operación.
///
/// Todo se calcula sobre las ventas **vigentes** del día (las
/// anuladas se reportan por separado y NO cuentan en totales, top de
/// productos ni comparativa de caja). Los avisos de stock negativo
/// informativos: no bloquean ni bloquean el reporte.
class ResumenDia extends Equatable {
  /// Día normalizado (00:00 local) del que es el resumen.
  final DateTime fecha;

  final int numVentas; // vigentes
  final double totalVentas; // suma de totales vigentes
  final int numAnuladas;
  final double totalAnulado;

  /// Totales por método, en orden canónico (los 7 códigos, con 0 si
  /// no hubo). Agrupados desde `pagos_venta` de ventas vigentes —
  /// misma convención que el corte de caja, por lo que una venta
  /// mixto aporta a cada método real y `totalMixtoInformativo` se
  /// superpone (es informativo).
  final List<MetodoTotal> totalesPorMetodo;
  final double totalMixtoInformativo;

  /// Top de productos más vendidos (cantidad desc, luego total desc).
  final List<ProductoMasVendido> topProductos;

  /// Ítems vendidos con stock negativo (informativo, no bloqueante).
  final int avisosStockNegativo;
  final List<String> productosStockNegativo; // nombres deduplicados

  /// Traza de fiados del día (ventas vigentes tipo 'fiado').
  final int numFiados;
  final double totalFiado; // monto financiado
  final double saldoPendienteFiados; // saldo vivo en fiados_creditos

  /// Cajas abiertas/cerradas ese día con su comparativa.
  final List<ResumenCajaDia> cajas;

  const ResumenDia({
    required this.fecha,
    required this.numVentas,
    required this.totalVentas,
    required this.numAnuladas,
    required this.totalAnulado,
    required this.totalesPorMetodo,
    required this.totalMixtoInformativo,
    required this.topProductos,
    required this.avisosStockNegativo,
    required this.productosStockNegativo,
    required this.numFiados,
    required this.totalFiado,
    required this.saldoPendienteFiados,
    required this.cajas,
    this.costoMercaderia = 0,
    this.utilidadBruta = 0,
    this.totalGastos = 0,
    this.gananciaNeta = 0,
  });

  /// Costo de mercadería vendida (COGS): Σ cantidad × costo_unitario
  /// de los ítems vigentes (Fase 4.1; histórico con costo 0 si no hubo).
  final double costoMercaderia;

  /// Utilidad bruta = ventas brutas − COGS.
  final double utilidadBruta;

  /// Egresos de caja del período (todos los medios).
  final double totalGastos;

  /// Ganancia neta = utilidad bruta − gastos.
  final double gananciaNeta;

  /// Código de los 7 métodos en orden canónico de presentación.
  static const List<String> metodosCanonicos = [
    'efectivo',
    'yape',
    'plin',
    'tarjeta',
    'transferencia',
    'fiado',
    'mixto',
  ];

  double totalDeMetodo(String codigo) => totalesPorMetodo
      .firstWhere(
        (m) => m.codigo == codigo,
        orElse: () => MetodoTotal(codigo: codigo, monto: 0),
      )
      .monto;

  @override
  List<Object?> get props => [
    fecha,
    numVentas,
    totalVentas,
    numAnuladas,
    totalAnulado,
    totalesPorMetodo,
    totalMixtoInformativo,
    topProductos,
    avisosStockNegativo,
    productosStockNegativo,
    numFiados,
    totalFiado,
    saldoPendienteFiados,
    cajas,
    costoMercaderia,
    utilidadBruta,
    totalGastos,
    gananciaNeta,
  ];
}
