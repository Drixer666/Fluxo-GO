import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/animation/motion_prefs.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/sales/domain/repositories/venta_repository.dart';
import 'package:fluxo_go/features/sales/domain/usecases/listar_ventas.dart';
import 'package:fluxo_go/features/sales/domain/services/ticket_generator.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:go_router/go_router.dart';
import 'package:fluxo_go/core/animation/app_background.dart';

/// Historial de ventas con filtros (rango de fechas, método de pago y
/// estado). Ruta full-screen `/historial`, accesible desde Ajustes y
/// desde el POS.
///
/// Se recarga automáticamente cuando [historialRefreshProvider] se
/// incrementa (p. ej. tras anular una venta en el detalle).
class HistorialVentasPage extends ConsumerStatefulWidget {
  const HistorialVentasPage({super.key});

  @override
  ConsumerState<HistorialVentasPage> createState() =>
      _HistorialVentasPageState();
}

class _HistorialVentasPageState extends ConsumerState<HistorialVentasPage>
    with SingleTickerProviderStateMixin {
  static const _rangoInicial = _RangoFechas.todo;

  DateTime? _desde;
  DateTime? _hasta;
  _RangoFechas _rango = _rangoInicial;
  String? _metodo; // null = todos
  String? _estado; // null = todas
  bool _cargando = true;
  List<VentaResumen> _ventas = const [];
  final _folioCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  // --- Stagger de entrada de tiles (Paso 14) ---
  // Patrón oficial: un controller + Interval por índice (topado para
  // listas largas). Se reinicia en cada carga/filtro; estático con
  // movimiento reducido.
  static const int _staggerMax = 12;
  static const int _staggerItemMs = 240;
  static const int _staggerStepMs = 45;

  AnimationController? _staggerCtrl;
  List<CurvedAnimation> _staggerAnims = const [];

  bool _reduceMotion() {
    final mq = MediaQuery.maybeOf(context);
    return (mq?.disableAnimations ?? false) || MotionPrefs.reduceMotion;
  }

  void _syncStagger(int count) {
    final n = count.clamp(0, _staggerMax);
    if (_reduceMotion() || n == 0) {
      _staggerAnims = const [];
      _staggerCtrl?.stop();
      return;
    }
    final totalMs = _staggerItemMs + _staggerStepMs * (n - 1);
    _staggerCtrl ??= AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    _staggerCtrl!.duration = Duration(milliseconds: totalMs);
    for (final a in _staggerAnims) {
      a.dispose();
    }
    _staggerAnims = List.generate(n, (i) {
      final startMs = _staggerStepMs * i;
      final endMs = startMs + _staggerItemMs;
      return CurvedAnimation(
        parent: _staggerCtrl!,
        curve: Interval(
          (startMs / totalMs).clamp(0.0, 1.0),
          (endMs / totalMs).clamp(0.0, 1.0),
          curve: Curves.easeOut,
        ),
      );
    });
    _staggerCtrl!.forward(from: 0);
  }

  Widget _staggerWrap(int index, Widget child) {
    if (index >= _staggerAnims.length) return child;
    // Solo fade (Paso 21): SlideTransition es un Transform y en
    // listas desplaza el área de toque respecto a lo pintado
    // (issue oficial flutter/flutter #39656).
    return FadeTransition(opacity: _staggerAnims[index], child: child);
  }

  void _buscarPorFolio(String folio) {
    final limpio = folio.trim();
    if (limpio.isEmpty) return;
    context.push('/ventas/$limpio');
  }

  @override
  void dispose() {
    _folioCtrl.dispose();
    for (final a in _staggerAnims) {
      a.dispose();
    }
    _staggerCtrl?.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _mostrarError(String message) async {
    _snack(message);
    await ref.read(soundFeedbackProvider).error();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final ventas = await ref
          .read(listarVentasProvider)
          .call(
            desde: _desde,
            hasta: _hasta,
            metodoPago: _metodo,
            estado: _estado,
          );
      if (!mounted) return;
      setState(() {
        _ventas = ventas;
        _cargando = false;
      });
      _syncStagger(ventas.length);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      await _mostrarError(e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      _snack('Error cargando el historial: $e');
    }
  }

  /// Aplica un rango rápido de fechas y recarga.
  void _aplicarRango(_RangoFechas rango) {
    final ahora = DateTime.now();
    DateTime? desde;
    DateTime? hasta;

    switch (rango) {
      case _RangoFechas.hoy:
        desde = DateTime(ahora.year, ahora.month, ahora.day);
        hasta = ahora;
      case _RangoFechas.ayer:
        final ayer = ahora.subtract(const Duration(days: 1));
        desde = DateTime(ayer.year, ayer.month, ayer.day);
        hasta = ayer.add(const Duration(hours: 23, minutes: 59));
      case _RangoFechas.dias7:
        desde = ahora.subtract(const Duration(days: 7));
      case _RangoFechas.dias30:
        desde = ahora.subtract(const Duration(days: 30));
      case _RangoFechas.todo:
        desde = null;
        hasta = null;
      case _RangoFechas.personalizado:
        return; // se resuelve con el date range picker
    }

    setState(() {
      _rango = rango;
      _desde = desde;
      _hasta = hasta;
    });
    _cargar();
  }

  Future<void> _rangoPersonalizado() async {
    final ahora = DateTime.now();
    final elegido = await showDateRangePicker(
      context: context,
      firstDate: DateTime(ahora.year - 5),
      lastDate: ahora,
      initialDateRange: (_desde != null && _hasta != null)
          ? DateTimeRange(start: _desde!, end: _hasta!)
          : null,
    );
    if (elegido == null || !mounted) return;

    setState(() {
      _rango = _RangoFechas.personalizado;
      _desde = DateTime(
        elegido.start.year,
        elegido.start.month,
        elegido.start.day,
      );
      _hasta = DateTime(
        elegido.end.year,
        elegido.end.month,
        elegido.end.day,
        23,
        59,
      );
    });
    await _cargar();
  }

  String _fmtHora(DateTime fecha) =>
      '${fecha.day}/${fecha.month} ${fecha.hour.toString().padLeft(2, '0')}:'
      '${fecha.minute.toString().padLeft(2, '0')}';

  Widget _chip(String texto, bool seleccionado, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(texto),
      selected: seleccionado,
      selectedColor: AppTheme.accentGreen.withValues(alpha: 0.3),
      labelStyle: TextStyle(
        color: seleccionado ? Colors.white : Colors.white70,
        fontSize: 13,
      ),
      onSelected: (_) => onTap(),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Recarga automática tras anular una venta desde el detalle.
    ref.listen<int>(historialRefreshProvider, (_, __) => _cargar());

    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: Column(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GlassCard(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.receipt_long_rounded,
                                color: AppTheme.accentGreen,
                                size: 32,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Historial de ventas',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      '${_ventas.length} ventas con los '
                                      'filtros actuales',
                                      style: const TextStyle(
                                        color: AppTheme.accentCyan,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Actualizar',
                                onPressed: _cargando ? null : _cargar,
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  color: AppTheme.accentCyan,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // --- Búsqueda directa por folio (Paso 18) ---
                      TextField(
                        controller: _folioCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Buscar por folio',
                          prefixIcon: Icon(
                            Icons.receipt_long_outlined,
                            color: AppTheme.accentCyan,
                          ),
                        ),
                        onSubmitted: _buscarPorFolio,
                      ),
                      const SizedBox(height: 10),

                      // --- Filtro de fechas ---
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _chip(
                            'Hoy',
                            _rango == _RangoFechas.hoy,
                            () => _aplicarRango(_RangoFechas.hoy),
                          ),
                          _chip(
                            'Ayer',
                            _rango == _RangoFechas.ayer,
                            () => _aplicarRango(_RangoFechas.ayer),
                          ),
                          _chip(
                            '7 días',
                            _rango == _RangoFechas.dias7,
                            () => _aplicarRango(_RangoFechas.dias7),
                          ),
                          _chip(
                            '30 días',
                            _rango == _RangoFechas.dias30,
                            () => _aplicarRango(_RangoFechas.dias30),
                          ),
                          _chip(
                            'Todo',
                            _rango == _RangoFechas.todo,
                            () => _aplicarRango(_RangoFechas.todo),
                          ),
                          _chip(
                            'Personalizado',
                            _rango == _RangoFechas.personalizado,
                            _rangoPersonalizado,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // --- Filtros de método y estado ---
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              initialValue: _metodo,
                              decoration: const InputDecoration(
                                labelText: 'Método de pago',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Todos'),
                                ),
                                ...ListarVentas.metodosValidos.map(
                                  (m) => DropdownMenuItem<String?>(
                                    value: m,
                                    child: Text(
                                      TicketGenerator.etiquetaMetodo(m),
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (v) {
                                setState(() => _metodo = v);
                                _cargar();
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              initialValue: _estado,
                              decoration: const InputDecoration(
                                labelText: 'Estado',
                                isDense: true,
                              ),
                              items: const [
                                DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Todas'),
                                ),
                                DropdownMenuItem<String?>(
                                  value: 'completada',
                                  child: Text('Vigentes'),
                                ),
                                DropdownMenuItem<String?>(
                                  value: 'anulada',
                                  child: Text('Anuladas'),
                                ),
                              ],
                              onChanged: (v) {
                                setState(() => _estado = v);
                                _cargar();
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(child: _lista()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _lista() {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_ventas.isEmpty) {
      return const Center(
        child: Text(
          'Sin ventas con estos filtros.',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      itemCount: _ventas.length,
      itemBuilder: (context, index) {
        final v = _ventas[index];
        final anulada = v.estado == 'anulada';
        return _staggerWrap(
          index,
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GlassCard(
              color: anulada ? const Color(0x1AFFFFFF) : null,
              borderColor: anulada ? AppTheme.borderDanger : null,
              child: ListTile(
                leading: Icon(
                  anulada ? Icons.cancel_rounded : Icons.check_circle_rounded,
                  color: anulada ? AppTheme.accentDanger : AppTheme.accentGreen,
                ),
                title: Text(
                  '${v.folio} · ${v.tipo}',
                  style: TextStyle(
                    color: anulada ? Colors.white38 : Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  '${_fmtHora(v.fecha)} · '
                  '${TicketGenerator.etiquetaMetodo(v.metodoPago)}'
                  '${!anulada && v.saldoPendiente > 0 ? ' · saldo '
                            '${CurrencyUtils.format(v.saldoPendiente)}' : ''}'
                  '${anulada ? ' · ANULADA' : ''}',
                  style: TextStyle(
                    color: anulada ? Colors.white38 : Colors.white70,
                    fontSize: 12,
                  ),
                ),
                trailing: Text(
                  CurrencyUtils.format(v.total),
                  style: TextStyle(
                    color: anulada ? Colors.white38 : AppTheme.accentGreen,
                  ).merge(AppTheme.money),
                ),
                onTap: () => context.push('/ventas/${v.folio}'),
              ),
            ),
          ),
        );
      },
    );
  }
}

enum _RangoFechas { hoy, ayer, dias7, dias30, todo, personalizado }
