import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/cash_drawer/data/datasources/gasto_local_datasource.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/corte_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/gasto_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/turno_caja.dart';
import 'package:fluxo_go/features/cash_drawer/presentation/providers/caja_providers.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/features/sales/domain/services/esc_pos_ticket.dart';
import 'package:fluxo_go/features/settings/presentation/providers/impresora_providers.dart';
import 'package:fluxo_go/features/settings/presentation/providers/metodos_pago_providers.dart';
import 'package:fluxo_go/features/settings/presentation/providers/negocio_providers.dart';
import 'package:fluxo_go/features/users/presentation/providers/usuario_providers.dart';
import 'package:fluxo_go/features/users/presentation/widgets/pin_dialog.dart';
import 'package:fluxo_go/core/animation/app_background.dart';

/// Pantalla de caja: estado del turno, apertura, cierre con arqueo
/// y cortes recientes.
///
/// Conectada a `ObtenerCajaActiva`, `AbrirCaja`, `CerrarCaja` y
/// `ListarCortes`. El POS consume el turno activo al cobrar.
class CajaPage extends ConsumerStatefulWidget {
  const CajaPage({super.key});

  @override
  ConsumerState<CajaPage> createState() => _CajaPageState();
}

class _CajaPageState extends ConsumerState<CajaPage> {
  final _nombreCtrl = TextEditingController(text: 'Caja 1');
  final _saldoInicialCtrl = TextEditingController(text: '0');
  final _saldoRealCtrl = TextEditingController();

  TurnoCaja? _turno;
  List<CorteCaja> _cortes = const [];
  bool _cargando = false;
  bool _procesando = false;

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _saldoInicialCtrl.dispose();
    _saldoRealCtrl.dispose();
    super.dispose();
  }

  double? _parseDouble(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  String _fmtFecha(DateTime? fecha) {
    if (fecha == null) return '—';
    final hora = fecha.hour.toString().padLeft(2, '0');
    final minuto = fecha.minute.toString().padLeft(2, '0');
    return '${fecha.day}/${fecha.month}/${fecha.year} $hora:$minuto';
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _mostrarError(String message) async {
    _snack(message);
    await ref.read(soundFeedbackProvider).error();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final turno = await ref.read(obtenerCajaActivaProvider).call();
      final cortes = await ref.read(listarCortesProvider).call();
      if (mounted) {
        setState(() {
          _turno = turno;
          _cortes = cortes;
          _cargando = false;
        });
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        _snack(e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        _snack('No se pudo cargar el estado de caja: $e');
      }
    }
  }

  Future<void> _abrir() async {
    // El responsable del turno debe estar identificado (sesión o PIN).
    final autorizada = await requerirAutorizacion(
      context,
      ref,
      motivo: 'Abrir caja — identifica al responsable del turno',
    );
    if (!autorizada || !mounted) return;
    final sesion = ref.read(usuarioSesionProvider);
    final usuarioId = sesion?.usuario.id;
    if (usuarioId == null || usuarioId <= 0) {
      await _mostrarError('No se pudo identificar al usuario responsable');
      return;
    }
    final saldoInicial = _parseDouble(_saldoInicialCtrl.text);
    if (saldoInicial == null || saldoInicial < 0) {
      await _mostrarError('Ingresa un saldo inicial válido');
      return;
    }

    setState(() => _procesando = true);
    try {
      final turno = await ref.read(abrirCajaProvider).call(
            nombre: _nombreCtrl.text,
            usuarioId: usuarioId,
            saldoInicial: saldoInicial,
          );
      if (!mounted) return;
      await ref.read(soundFeedbackProvider).success();
      _snack('Caja abierta: ${turno.nombre} (id ${turno.id})');
      await _cargar();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error al abrir caja: $e');
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  Future<void> _cerrar() async {
    final turno = _turno;
    if (turno == null || turno.id == null) {
      await _mostrarError(
        'No hay un turno activo cargado. Toca «Actualizar estado».',
      );
      return;
    }
    // Cerrar caja es una acción sensible: exige identidad confirmada.
    final autorizada = await requerirAutorizacion(
      context,
      ref,
      motivo: 'Cerrar caja — confirma tu identidad',
    );
    if (!autorizada || !mounted) return;
    final saldoReal = _parseDouble(_saldoRealCtrl.text);
    if (saldoReal == null || saldoReal < 0) {
      await _mostrarError('Ingresa el saldo real contado (arqueo)');
      return;
    }

    setState(() => _procesando = true);
    try {
      final corte = await ref.read(cerrarCajaProvider).call(
            turnoId: turno.id!,
            saldoReal: saldoReal,
          );
      if (!mounted) return;

      final sound = ref.read(soundFeedbackProvider);
      if (corte.diferencia != 0) {
        await sound.alert();
      } else {
        await sound.success();
      }

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Corte ${corte.estado}'),
          content: Text(
            'Caja: ${turno.nombre} (id ${corte.cajaId})\n'
            'Efectivo: ${CurrencyUtils.format(corte.totalEfectivo)}\n'
            'Yape: ${CurrencyUtils.format(corte.totalYape)}\n'
            'Plin: ${CurrencyUtils.format(corte.totalPlin)}\n'
            'Tarjeta: ${CurrencyUtils.format(corte.totalTarjeta)}\n'
            'Transferencia: ${CurrencyUtils.format(corte.totalTransferencia)}\n'
            'Fiado: ${CurrencyUtils.format(corte.totalFiado)}\n'
            'Mixto (informativo): ${CurrencyUtils.format(corte.totalMixto)}\n'
            'Egresos en efectivo: -${CurrencyUtils.format(corte.totalEgresosEfectivo)}\n'
            'Esperado: ${CurrencyUtils.format(corte.saldoEsperado)}\n'
            'Real: ${CurrencyUtils.format(corte.saldoReal)}\n'
            'Diferencia: ${CurrencyUtils.format(corte.diferencia)}',
          ),
          actions: [
            TextButton.icon(
              onPressed: () => _imprimirCorte(corte, turno.nombre),
              icon: const Icon(Icons.print_rounded),
              label: const Text('Imprimir'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      _saldoRealCtrl.clear();
      await _cargar();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error al cerrar caja: $e');
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  /// Registrar o editar un egreso del turno (Fase 2). Solo con turno
  /// abierto; los cambios encolan a sync solos.
  Future<void> _registrarOEditarGasto(
    TurnoCaja turno, {
    GastoCaja? gasto,
  }) async {
    if (turno.estado != 'abierta' || turno.id == null) {
      await _mostrarError(
        'Solo puedes registrar egresos con un turno abierto.',
      );
      return;
    }
    final metodos =
        ref.read(metodosActivosProvider).valueOrNull ?? const [];
    final conceptoCtrl = TextEditingController(text: gasto?.concepto ?? '');
    final montoCtrl = TextEditingController(
      text: gasto == null ? '' : gasto.monto.toStringAsFixed(2),
    );
    var categoria = gasto?.categoria ?? 'otro';
    int? metodoId = gasto?.metodoPagoId;
    if (metodoId == null) {
      for (final m in metodos) {
        if (m.codigo == 'efectivo') {
          metodoId = m.id;
          break;
        }
      }
    }
    final datos = await showDialog<(String, String, String, int?)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(gasto == null ? 'Registrar egreso' : 'Editar egreso'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: conceptoCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Concepto'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: montoCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Monto ${CurrencyUtils.simbolo}',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: categoria,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: [
                  for (final c in GastoLocalDatasource.categorias)
                    DropdownMenuItem<String>(
                      value: c,
                      child: Text(GastoLocalDatasource.etiquetaCategoria(c)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setLocal(() => categoria = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                initialValue: metodoId,
                decoration:
                    const InputDecoration(labelText: 'Pagado con'),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Sin clasificar'),
                  ),
                  for (final m in metodos)
                    DropdownMenuItem<int?>(
                      value: m.id,
                      child: Text(m.nombre),
                    ),
                ],
                onChanged: (v) => setLocal(() => metodoId = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                ctx,
                (
                  conceptoCtrl.text.trim(),
                  montoCtrl.text.trim(),
                  categoria,
                  metodoId,
                ),
              ),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    conceptoCtrl.dispose();
    montoCtrl.dispose();
    if (datos == null || !mounted) return;
    final monto = double.tryParse(datos.$2.replaceAll(',', '.'));
    if (datos.$1.isEmpty || monto == null || monto <= 0) {
      await _mostrarError(
        'Escribe el concepto y un monto mayor a 0.',
      );
      return;
    }
    try {
      final ds = ref.read(gastoDatasourceProvider);
      if (gasto == null) {
        await ds.registrar(
          turnoCajaId: turno.id!,
          monto: monto,
          concepto: datos.$1,
          categoria: datos.$3,
          metodoPagoId: datos.$4,
        );
      } else {
        await ds.actualizar(
          gasto.id!,
          monto: monto,
          concepto: datos.$1,
          categoria: datos.$3,
          metodoPagoId: datos.$4,
        );
      }
      ref.invalidate(gastosTurnoProvider(turno.id!));
      ref.invalidate(desgloseMetodosTurnoProvider(turno.id!));
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    }
  }

  /// Anular un egreso con confirmación (borrado local + tombstone sync).
  Future<void> _eliminarGasto(GastoCaja gasto) async {
    if (gasto.id == null) return;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Anular egreso'),
        content: Text(
          'Se anulará «${gasto.concepto}» '
          '(${CurrencyUtils.format(gasto.monto)}). ¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Anular'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    await ref.read(gastoDatasourceProvider).eliminar(gasto.id!);
    ref.invalidate(gastosTurnoProvider(gasto.turnoCajaId));
  }

  /// Imprime el corte en la térmica configurada (Fase 2.3).
  Future<void> _imprimirCorte(CorteCaja corte, String cajaNombre) async {
    final servicio = ref.read(impresoraTermicaServiceProvider);
    final cfg = await servicio.leerConfig();
    if (!mounted) return;
    if (cfg == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Configura una impresora térmica en Ajustes.'),
        ),
      );
      return;
    }
    final negocio = ref.read(negocioConfigProvider).valueOrNull;
    try {
      final bytes =
          await EscPosTicketBuilder(anchoMm: cfg.anchoMm).buildCorte(
        corte: corte,
        cajaNombre: cajaNombre,
        nombreNegocio: negocio?.nombre,
        logoRuta: negocio?.logoRuta,
      );
      await servicio.imprimir(bytes, cfg);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Corte enviado a la impresora.')),
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo imprimir: $e')),
        );
      }
    }
  }

  Widget _titulo(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppTheme.accentCyan,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _fila(String label, String valor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white70)),
          Text(
            valor,
            style: const TextStyle(color: Colors.white),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final turno = _turno;
    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const GlassCard(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Icon(
                            Icons.account_balance_wallet_rounded,
                            color: AppTheme.accentGreen,
                            size: 36,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Caja — Apertura y corte',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Fluxo GO · Turno activo para el POS',
                                  style: TextStyle(
                                    color: AppTheme.accentCyan,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // --- Estado actual ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Estado actual'),
                          if (turno == null)
                            const Text(
                              'Sin turno activo cargado. Toca «Actualizar '
                              'estado» para consultar la base local.',
                              style: TextStyle(color: Colors.white70),
                            )
                          else ...[
                            _fila('Caja', '${turno.nombre} (id ${turno.id})'),
                            _fila('Estado', turno.estado),
                            _fila('Usuario', '${turno.usuarioId}'),
                            _fila(
                              'Saldo inicial',
                              CurrencyUtils.format(turno.saldoInicial),
                            ),
                            _fila(
                              'Saldo actual',
                              CurrencyUtils.format(turno.saldoActual),
                            ),
                            _fila(
                              'Apertura',
                              _fmtFecha(turno.fechaApertura),
                            ),
                            if (turno.id != null) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'Cobrado por medio de pago',
                                style: TextStyle(
                                  color: AppTheme.accentCyan,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              ...ref
                                  .watch(
                                    desgloseMetodosTurnoProvider(turno.id!),
                                  )
                                  .when(
                                    loading: () => [
                                      _fila('Cargando desglose…', ''),
                                    ],
                                    error: (_, __) => [
                                      _fila('Sin desglose disponible', ''),
                                    ],
                                    data: (totales) {
                                      final etiquetas = ref
                                              .watch(etiquetasMetodoProvider)
                                              .valueOrNull ??
                                          const <String, String>{};
                                      final entradas =
                                          totales.entries.toList()
                                            ..sort((a, b) =>
                                                b.value.compareTo(a.value));
                                      return [
                                        for (final e in entradas)
                                          _fila(
                                            '· ${etiquetas[e.key] ?? e.key}',
                                            CurrencyUtils.format(e.value),
                                          ),
                                      ];
                                    },
                                  ),
                            ],
                          ],
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 46,
                            child: GlassButton(
                              onPressed: _cargando ? null : _cargar,
                              color: AppTheme.accentCyan,
                              child: Text(
                                _cargando
                                    ? 'Actualizando...'
                                    : 'Actualizar estado',
                                style: const TextStyle(
                                  color: Colors.black,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // --- Egresos del turno (Fase 2) ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Egresos del turno'),
                          if (turno == null || turno.estado != 'abierta')
                            const Text(
                              'Abre un turno para registrar egresos '
                              '(proveedor, pasaje, servicios, retiros…).',
                              style: TextStyle(color: Colors.white70),
                            )
                          else ...[
                            ...ref
                                .watch(gastosTurnoProvider(turno.id!))
                                .when(
                                  loading: () => [
                                    const Text(
                                      'Cargando egresos…',
                                      style: TextStyle(color: Colors.white70),
                                    ),
                                  ],
                                  error: (_, __) => [
                                    const Text(
                                      'No se pudieron cargar los egresos.',
                                      style: TextStyle(color: Colors.white70),
                                    ),
                                  ],
                                  data: (gastos) {
                                    if (gastos.isEmpty) {
                                      return [
                                        const Text(
                                          'Sin egresos en este turno.',
                                          style:
                                              TextStyle(color: Colors.white70),
                                        ),
                                      ];
                                    }
                                    final metodos = ref
                                            .watch(metodosPagoProvider)
                                            .valueOrNull ??
                                        const [];
                                    String nombreMetodo(int? id) {
                                      for (final m in metodos) {
                                        if (m.id == id) return m.nombre;
                                      }
                                      return 'Sin clasificar';
                                    }

                                    return [
                                      for (final g in gastos)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 4,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      g.concepto,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                    Text(
                                                      '${GastoLocalDatasource.etiquetaCategoria(g.categoria)} · '
                                                      '${nombreMetodo(g.metodoPagoId)} · '
                                                      '${_fmtFecha(g.fecha)}',
                                                      style: const TextStyle(
                                                        color: Colors.white54,
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Text(
                                                '-${CurrencyUtils.format(g.monto)}',
                                                style: const TextStyle(
                                                  color:
                                                      AppTheme.accentDanger,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Editar egreso',
                                                icon: const Icon(
                                                  Icons.edit_rounded,
                                                  size: 18,
                                                ),
                                                onPressed: () =>
                                                    _registrarOEditarGasto(
                                                  turno,
                                                  gasto: g,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Anular egreso',
                                                icon: const Icon(
                                                  Icons.delete_outline_rounded,
                                                  size: 18,
                                                  color: AppTheme.accentDanger,
                                                ),
                                                onPressed: () =>
                                                    _eliminarGasto(g),
                                              ),
                                            ],
                                          ),
                                        ),
                                      const Divider(height: 16),
                                      _fila(
                                        'Total egresos',
                                        CurrencyUtils.format(
                                          gastos.fold<double>(
                                            0,
                                            (acc, g) => acc + g.monto,
                                          ),
                                        ),
                                      ),
                                    ];
                                  },
                                ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 46,
                              child: GlassButton(
                                onPressed: () =>
                                    _registrarOEditarGasto(turno),
                                color: AppTheme.accentGreen,
                                child: const Text(
                                  'Registrar egreso',
                                  style: TextStyle(
                                    color: Colors.black,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // --- Abrir turno ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Abrir turno'),
                          TextField(
                            controller: _nombreCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nombre de la caja',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _saldoInicialCtrl,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText:
                                  'Saldo inicial ${CurrencyUtils.simbolo}',
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 50,
                            child: GlassButton(
                              onPressed: _procesando ? null : _abrir,
                              child: const Text(
                                'Abrir caja',
                                style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // --- Cerrar turno ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Cerrar turno (arqueo)'),
                          TextField(
                            controller: _saldoRealCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText:
                                  'Saldo real contado ${CurrencyUtils.simbolo}',
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 50,
                            child: GlassButton(
                              onPressed: _procesando ? null : _cerrar,
                              color: AppTheme.accentDanger,
                              child: const Text(
                                'Cerrar caja y hacer corte',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // --- Cortes recientes ---
                  _titulo('Cortes recientes'),
                  if (_cortes.isEmpty)
                    const GlassCard(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Sin cortes registrados todavía.',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    )
                  else
                    ..._cortes.map(
                      (c) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GlassCard(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Caja ${c.cajaId} · ${_fmtFecha(c.fecha)}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        'Esperado ${CurrencyUtils.format(c.saldoEsperado)} · '
                                        'Real ${CurrencyUtils.format(c.saldoReal)}',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  CurrencyUtils.format(c.diferencia),
                                  style: TextStyle(
                                    color: c.estaCuadrado
                                        ? AppTheme.accentGreen
                                        : AppTheme.accentDanger,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  c.estado,
                                  style: TextStyle(
                                    color: c.estaCuadrado
                                        ? AppTheme.accentGreen
                                        : AppTheme.accentDanger,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
