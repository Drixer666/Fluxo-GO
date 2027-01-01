import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart'; // HapticFeedback (no lo re-exporta material)
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/animation/dot_matrix.dart';
import 'package:fluxo_go/core/animation/staggered_entrance.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/reports/domain/entities/resumen_caja_dia.dart';
import 'package:fluxo_go/features/reports/domain/entities/resumen_dia.dart';
import 'package:fluxo_go/features/reports/domain/services/resumen_dia_formatter.dart';
import 'package:fluxo_go/features/reports/presentation/providers/reporte_providers.dart';
import 'package:fluxo_go/features/sales/domain/services/ticket_generator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:fluxo_go/core/animation/app_background.dart';

/// Tablero de reportes del día (ruta full-screen `/reportes`).
///
/// Muestra totales por método de pago, productos más vendidos,
/// comparativa apertura/cierre de caja (descontando ventas anuladas),
/// traza de fiados y avisos de stock negativo (informativos, no
/// bloqueantes). Exporta el resumen como texto compartible.
///
/// Solo lectura: no aplica gates de administrador (igual que el
/// historial de ventas del Paso 11); las acciones sensibles siguen
/// protegidas en sus propias pantallas.
class ReportesPage extends ConsumerStatefulWidget {
  const ReportesPage({super.key});

  @override
  ConsumerState<ReportesPage> createState() => _ReportesPageState();
}

class _ReportesPageState extends ConsumerState<ReportesPage> {
  DateTime _fecha = DateTime.now();
  ResumenDia? _resumen;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final resumen = await ref
          .read(obtenerResumenDiaProvider)
          .call(fecha: _fecha);
      if (!mounted) return;
      setState(() {
        _resumen = resumen;
        _cargando = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'Error cargando el resumen: $e';
      });
    }
  }

  void _setFecha(DateTime fecha) {
    _fecha = fecha;
    _cargar();
  }

  Future<void> _elegirFecha() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(DateTime.now().year - 5),
      lastDate: DateTime.now(),
    );
    if (elegida == null || !mounted) return;
    _setFecha(elegida);
  }

  Future<void> _exportar() async {
    final r = _resumen;
    if (r == null) return;
    final texto = ResumenDiaFormatter.formatear(r);
    try {
      HapticFeedback.lightImpact();
      await Share.share(
        texto,
        subject: 'Resumen ${_fmtFecha(r.fecha)} — Fluxo GO',
      );
    } catch (e) {
      _snack('No se pudo compartir: $e');
    }
  }

  String _fmtFecha(DateTime f) => '${f.day}/${f.month}/${f.year}';

  bool _esMismoDia(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _titulo(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppTheme.accentCyan,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  // ===========================================================================
  // Gráficos de reportes (Fase 4.4) — fl_chart
  // ===========================================================================

  static const List<Color> _paleta = [
    AppTheme.accentGreen,
    AppTheme.accentCyan,
    AppTheme.accentWarning,
    AppTheme.accentDanger,
    Color(0xFF8AB4F8),
    Color(0xFFCE93D8),
    Colors.white38,
  ];

  static String _etiquetaCorta(String codigo) {
    switch (codigo) {
      case 'efectivo':
        return 'Efectivo';
      case 'yape':
        return 'Yape';
      case 'plin':
        return 'Plin';
      case 'tarjeta':
        return 'Tarjeta';
      case 'transferencia':
        return 'Transf.';
      case 'fiado':
        return 'Fiado';
      case 'mixto':
        return 'Mixto';
      default:
        return codigo;
    }
  }

  List<Widget> _seccionesGraficos(ResumenDia r) {
    final graficos = ref.watch(graficosReportesProvider(_fecha));
    return [
      if (graficos.hasValue) ...[
        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _titulo('Semana actual vs anterior'),
                SizedBox(
                  height: 170,
                  child: _barComparativa(
                    [
                      graficos.value!.semanaActual.fold<double>(
                        0,
                        (a, b) => a + b,
                      ),
                      graficos.value!.semanaAnterior.fold<double>(
                        0,
                        (a, b) => a + b,
                      ),
                    ],
                    const ['Esta sem.', 'Anterior'],
                  ),
                ),
                const SizedBox(height: 10),
                _titulo('Mes actual vs anterior'),
                SizedBox(
                  height: 150,
                  child: _barComparativa(
                    [graficos.value!.mesActual, graficos.value!.mesAnterior],
                    const ['Este mes', 'Anterior'],
                  ),
                ),
                const SizedBox(height: 10),
                _titulo('Horas pico'),
                SizedBox(
                  height: 150,
                  child: BarChart(
                    BarChartData(
                      alignment: BarChartAlignment.spaceAround,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: 6,
                            getTitlesWidget: (valor, meta) {
                              if (valor != valor.roundToDouble()) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${valor.toInt()}h',
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 10,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barTouchData: BarTouchData(
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipItem: (group, groupIndex, rod, rodIndex) {
                            return BarTooltipItem(
                              '${group.x}h\n${CurrencyUtils.format(rod.toY)}',
                              const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            );
                          },
                        ),
                      ),
                      barGroups: [
                        for (var h = 0; h < graficos.value!.horas.length; h++)
                          BarChartGroupData(
                            x: h,
                            barRods: [
                              BarChartRodData(
                                toY: graficos.value!.horas[h],
                                color: h >= 6 && h <= 21
                                    ? AppTheme.accentCyan
                                    : Colors.white24,
                                width: 6,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _mejoresPeoresDias(graficos.value!),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
      ],
      if (graficos.hasError)
        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              'No se pudieron cargar los gráficos: ${graficos.error}',
              style: const TextStyle(color: AppTheme.accentDanger),
            ),
          ),
        ),
      // --- Métodos de pago (circular) ---
      if (r.totalVentas > 0)
        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _titulo('Métodos de pago'),
                SizedBox(
                  height: 190,
                  child: Row(
                    children: [
                      Expanded(
                        child: PieChart(
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 28,
                            sections: [
                              for (
                                var i = 0;
                                i < r.totalesPorMetodo.length;
                                i++
                              )
                                if (r.totalesPorMetodo[i].monto > 0)
                                  PieChartSectionData(
                                    value: r.totalesPorMetodo[i].monto,
                                    color: _paleta[i % _paleta.length],
                                    radius: 52,
                                    title:
                                        '${(r.totalesPorMetodo[i].monto / r.totalVentas * 100).toStringAsFixed(0)}%',
                                    titleStyle: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < r.totalesPorMetodo.length; i++)
                            if (r.totalesPorMetodo[i].monto > 0)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: _paleta[i % _paleta.length],
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _etiquetaCorta(
                                        r.totalesPorMetodo[i].codigo,
                                      ),
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                    Text(
                                      '  ${CurrencyUtils.format(r.totalesPorMetodo[i].monto)}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 14),
    ];
  }

  Widget _barComparativa(List<double> valores, List<String> etiquetas) {
    final maximo = valores.fold<double>(0, (m, v) => v > m ? v : m);
    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maximo > 0 ? maximo * 1.25 : 1,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              return BarTooltipItem(
                '${etiquetas[group.x]}\n${CurrencyUtils.format(rod.toY)}',
                const TextStyle(color: Colors.white, fontSize: 11),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (valor, meta) {
                final i = valor.toInt();
                if (i < 0 || i >= etiquetas.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    etiquetas[i],
                    style: const TextStyle(color: Colors.white54, fontSize: 10),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < valores.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: valores[i],
                  color: i == 0 ? AppTheme.accentGreen : Colors.white24,
                  width: 34,
                  borderRadius: BorderRadius.circular(5),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _mejoresPeoresDias(GraficosReportes g) {
    // Etiquetas: los 7 días terminando en _fecha.
    final dia = DateTime(_fecha.year, _fecha.month, _fecha.day);
    String etiquetaDe(int i) {
      final f = dia.subtract(Duration(days: 6 - i));
      return '${f.day}/${f.month}';
    }

    var mejor = 0;
    var peor = 0;
    var conVentas = false;
    for (var i = 0; i < g.semanaActual.length; i++) {
      if (g.semanaActual[i] > 0) conVentas = true;
      if (g.semanaActual[i] > g.semanaActual[mejor]) mejor = i;
      if (g.semanaActual[i] < g.semanaActual[peor]) peor = i;
    }
    if (!conVentas) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fila(
          'Mejor día de la semana',
          '${etiquetaDe(mejor)} · ${CurrencyUtils.format(g.semanaActual[mejor])}',
          colorDer: AppTheme.accentGreen,
        ),
        _fila(
          'Día flojo',
          '${etiquetaDe(peor)} · ${CurrencyUtils.format(g.semanaActual[peor])}',
          colorDer: Colors.white54,
        ),
      ],
    );
  }

  Widget _fila(String izq, String der, {Color? colorDer}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(izq, style: const TextStyle(color: Colors.white70)),
          ),
          Text(
            der,
            style: TextStyle(color: colorDer ?? Colors.white)
                .merge(AppTheme.money),
          ),
        ],
      ),
    );
  }

  List<Widget> _secciones(ResumenDia r) {
    return [
      // --- Ventas del día ---
      GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _titulo('Ventas del ${_fmtFecha(r.fecha)}'),
              const DotMatrixDivider(),
              const SizedBox(height: 8),
              _fila('Vigentes', '${r.numVentas}'),
              _fila(
                'Total ventas',
                CurrencyUtils.format(r.totalVentas),
                colorDer: AppTheme.accentGreen,
              ),
              _fila(
                'Anuladas (descontadas)',
                '${r.numAnuladas} · ${CurrencyUtils.format(r.totalAnulado)}',
                colorDer: r.numAnuladas > 0
                    ? AppTheme.accentDanger
                    : Colors.white38,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),

      // --- Totales por método ---
      GlassCard(
        borderColor: AppTheme.borderCyan,
        borderWidth: 1.5,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _titulo('Totales por método de pago'),
              ...r.totalesPorMetodo.map(
                (m) => _fila(
                  '${TicketGenerator.etiquetaMetodo(m.codigo)}'
                  '${r.totalVentas > 0 ? ' (${(m.monto / r.totalVentas * 100).toStringAsFixed(1)}%)' : ''}',
                  CurrencyUtils.format(m.monto),
                  colorDer: m.monto > 0 ? null : Colors.white38,
                ),
              ),
              _fila(
                'Mixto (informativo)',
                CurrencyUtils.format(r.totalMixtoInformativo),
                colorDer: Colors.white38,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),

      // --- Rentabilidad (Fase 4.1) ---
      GlassCard(
        borderColor: AppTheme.borderEmerald,
        borderWidth: 1.5,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _titulo('Rentabilidad'),
              _fila(
                'Ventas brutas',
                CurrencyUtils.format(r.totalVentas),
                colorDer: AppTheme.accentGreen,
              ),
              _fila(
                'Costo de mercadería (COGS)',
                CurrencyUtils.format(r.costoMercaderia),
                colorDer: AppTheme.accentDanger,
              ),
              _fila(
                'Utilidad bruta',
                CurrencyUtils.format(r.utilidadBruta),
                colorDer: AppTheme.accentCyan,
              ),
              _fila(
                'Gastos / egresos',
                CurrencyUtils.format(r.totalGastos),
                colorDer: AppTheme.accentWarning,
              ),
              _fila(
                'Ganancia neta',
                CurrencyUtils.format(r.gananciaNeta),
                colorDer: r.gananciaNeta >= 0
                    ? AppTheme.accentGreen
                    : AppTheme.accentDanger,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),

      // --- Gráficos (Fase 4.4) ---
      ..._seccionesGraficos(r),

      // --- Comparativa de cajas ---
      ...r.cajas.map(_cardCaja),
      if (r.cajas.isEmpty)
        const GlassCard(
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Text(
              'Sin turnos de caja este día.',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ),
      const SizedBox(height: 14),

      // --- Top productos ---
      GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _titulo('Productos más vendidos'),
              if (r.topProductos.isEmpty)
                const Text(
                  'Sin ventas vigentes.',
                  style: TextStyle(color: Colors.white70),
                )
              else
                ...List.generate(r.topProductos.length, (i) {
                  final p = r.topProductos[i];
                  return _fila(
                    '${i + 1}. ${p.nombre} x${CurrencyUtils.cantidad(p.cantidad)}',
                    CurrencyUtils.format(p.total),
                  );
                }),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),

      // --- Fiados ---
      GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _titulo('Fiados del día'),
              _fila('Créditos', '${r.numFiados}'),
              _fila('Financiado', CurrencyUtils.format(r.totalFiado)),
              _fila(
                'Saldo pendiente',
                CurrencyUtils.format(r.saldoPendienteFiados),
                colorDer: r.saldoPendienteFiados > 0
                    ? AppTheme.accentDanger
                    : AppTheme.accentGreen,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),

      // --- Avisos de stock negativo ---
      GlassCard(
        color: r.avisosStockNegativo > 0 ? const Color(0x33FFB300) : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _titulo('Stock negativo (informativo, no bloquea)'),
              if (r.avisosStockNegativo == 0)
                const Text(
                  'Sin avisos en las ventas del día.',
                  style: TextStyle(color: Colors.white70),
                )
              else ...[
                Text(
                  '${r.avisosStockNegativo} aviso(s) en ventas vigentes:',
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 6),
                ...r.productosStockNegativo.map(
                  (nombre) => Text(
                    '• $nombre',
                    style: const TextStyle(
                      color: AppTheme.accentDanger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 24),
    ];
  }

  Widget _cardCaja(ResumenCajaDia c) {
    final badgeColor = c.corteEstado == 'cuadrado'
        ? AppTheme.accentGreen
        : c.corteEstado == 'desajustado'
        ? AppTheme.accentDanger
        : AppTheme.accentCyan;
    final etiqueta = c.tieneCorte
        ? 'cerrada · ${c.corteEstado ?? 'corte'}'
        : 'abierta';

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: _titulo('Caja ${c.nombre}')),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      etiqueta,
                      style: TextStyle(
                        color: badgeColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              _fila('Apertura', CurrencyUtils.format(c.saldoInicial)),
              _fila(
                'Efectivo ventas (sin anuladas)',
                CurrencyUtils.format(c.ventasEfectivo),
              ),
              _fila(
                'Esperado',
                CurrencyUtils.format(c.saldoEsperado),
                colorDer: AppTheme.accentGreen,
              ),
              _fila(
                'Real',
                c.saldoReal != null
                    ? CurrencyUtils.format(c.saldoReal!)
                    : '— (turno abierto)',
              ),
              _fila(
                'Diferencia',
                c.diferencia != null
                    ? CurrencyUtils.format(c.diferencia!)
                    : '—',
                colorDer: c.diferencia == null
                    ? Colors.white38
                    : (c.diferencia == 0
                          ? AppTheme.accentGreen
                          : AppTheme.accentDanger),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _resumen;
    final hoy = DateTime.now();
    final ayer = hoy.subtract(const Duration(days: 1));

    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: Column(
              children: [
                // --- Encabezado ---
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: AppTheme.accentCyan,
                        ),
                      ),
                      const Expanded(
                        child: Text(
                          'Reportes del día',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Elegir fecha',
                        onPressed: _elegirFecha,
                        icon: const Icon(
                          Icons.calendar_month_rounded,
                          color: AppTheme.accentCyan,
                        ),
                      ),
                    ],
                  ),
                ),

                // --- Chips de fecha ---
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Hoy'),
                        selected: _esMismoDia(_fecha, hoy),
                        selectedColor: AppTheme.accentGreen.withValues(
                          alpha: 0.3,
                        ),
                        labelStyle: TextStyle(
                          color: _esMismoDia(_fecha, hoy)
                              ? Colors.white
                              : Colors.white70,
                        ),
                        onSelected: (_) => _setFecha(hoy),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Ayer'),
                        selected: _esMismoDia(_fecha, ayer),
                        selectedColor: AppTheme.accentGreen.withValues(
                          alpha: 0.3,
                        ),
                        labelStyle: TextStyle(
                          color: _esMismoDia(_fecha, ayer)
                              ? Colors.white
                              : Colors.white70,
                        ),
                        onSelected: (_) => _setFecha(ayer),
                      ),
                      const Spacer(),
                      Text(
                        _fmtFecha(_fecha),
                        style: const TextStyle(
                          color: AppTheme.accentCyan,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),

                // --- Contenido ---
                Expanded(
                  child: _cargando
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                color: AppTheme.accentDanger,
                              ),
                            ),
                          ),
                        )
                      : r == null
                      ? const SizedBox.shrink()
                      : RefreshIndicator(
                          onRefresh: _cargar,
                          color: AppTheme.accentGreen,
                          child: SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                            child: StaggeredEntrance(
                              // Entrada escalonada sutil de las secciones (Paso 14);
                              // se reinicia al cambiar de fecha.
                              reloadToken: _fecha,
                              children: _secciones(r),
                            ),
                          ),
                        ),
                ),

                // --- Exportar ---
                if (r != null && !_cargando && _error == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                    child: SizedBox(
                      height: 50,
                      child: GlassButton(
                        onPressed: _exportar,
                        child: const Text(
                          'Exportar resumen',
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
