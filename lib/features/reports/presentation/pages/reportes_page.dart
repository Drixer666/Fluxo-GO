import 'package:material_ui/material_ui.dart';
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final resumen =
          await ref.read(obtenerResumenDiaProvider).call(fecha: _fecha);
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

  String _fmtFecha(DateTime f) =>
      '${f.day}/${f.month}/${f.year}';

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
            style: TextStyle(
              color: colorDer ?? Colors.white,
            ).merge(AppTheme.money),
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
                    '${i + 1}. ${p.nombre} x${p.cantidad}',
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
        color: r.avisosStockNegativo > 0
            ? const Color(0x33FFB300)
            : null,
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
                  Expanded(
                    child: _titulo('Caja ${c.nombre}'),
                  ),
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
                        selectedColor:
                            AppTheme.accentGreen.withValues(alpha: 0.3),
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
                        selectedColor:
                            AppTheme.accentGreen.withValues(alpha: 0.3),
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
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      0,
                                      20,
                                      10,
                                    ),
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
