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
import 'package:fluxo_go/core/widgets/nube_pill.dart';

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

  @override
  void initState() {
    super.initState();
    // Estado vivo al mostrar la pantalla: header y hero dependen del
    // turno (antes solo se cargaba con «Actualizar estado»).
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargar());
  }

  String? _errorCorte; // error inline del bottom sheet de arqueo.

  double? _parseDouble(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  String _fmtFecha(DateTime? fecha) {
    if (fecha == null) return '—';
    final hora = fecha.hour.toString().padLeft(2, '0');
    final minuto = fecha.minute.toString().padLeft(2, '0');
    return '${fecha.day}/${fecha.month}/${fecha.year} $hora:$minuto';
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
      final turno = await ref
          .read(abrirCajaProvider)
          .call(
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
      final corte = await ref
          .read(cerrarCajaProvider)
          .call(turnoId: turno.id!, saldoReal: saldoReal);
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
    final metodos = ref.read(metodosActivosProvider).valueOrNull ?? const [];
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
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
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
                decoration: const InputDecoration(labelText: 'Pagado con'),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Sin clasificar'),
                  ),
                  for (final m in metodos)
                    DropdownMenuItem<int?>(value: m.id, child: Text(m.nombre)),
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
              onPressed: () => Navigator.pop(ctx, (
                conceptoCtrl.text.trim(),
                montoCtrl.text.trim(),
                categoria,
                metodoId,
              )),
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
      await _mostrarError('Escribe el concepto y un monto mayor a 0.');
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
      final bytes = await EscPosTicketBuilder(anchoMm: cfg.anchoMm).buildCorte(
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('No se pudo imprimir: $e')));
      }
    }
  }

  Widget _titulo(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppTheme.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // ===========================================================================
  // Rediseño 2027 §3 — Caja
  // ===========================================================================

  String _fmtHora(DateTime? fecha) {
    if (fecha == null) return '—';
    final h = fecha.hour;
    final m = fecha.minute.toString().padLeft(2, '0');
    final periodo = h < 12 ? 'a.m.' : 'p.m.';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:$m $periodo';
  }

  IconData _iconoMetodo(String codigo) {
    switch (codigo) {
      case 'efectivo':
        return Icons.payments_rounded;
      case 'yape':
        return Icons.qr_code_2_rounded;
      case 'plin':
        return Icons.bolt_rounded;
      case 'tarjeta':
        return Icons.credit_card_rounded;
      case 'transferencia':
        return Icons.swap_horiz_rounded;
      case 'fiado':
        return Icons.receipt_long_rounded;
      case 'mixto':
        return Icons.call_split_rounded;
      default:
        return Icons.payments_rounded;
    }
  }

  BoxDecoration _decoTarjeta({double radio = 16}) => BoxDecoration(
    color: AppTheme.surfaceCard,
    borderRadius: BorderRadius.circular(radio),
    border: Border.all(color: AppTheme.borderSubtle),
  );

  @override
  Widget build(BuildContext context) {
    final turno = _turno;
    final abierta = turno != null && turno.estado == 'abierta';
    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _headerCaja(turno, abierta),
                  const SizedBox(height: 14),
                  // Regla de estado clave: NUNCA Abrir y Cerrar a la vez.
                  if (!abierta) ...[
                    _avisoCerrada(),
                    const SizedBox(height: 12),
                    _tarjetaAbrirTurno(),
                  ] else ...[
                    _heroEfectivoEsperado(turno),
                    const SizedBox(height: 12),
                    _tarjetaPorMetodo(turno),
                    const SizedBox(height: 12),
                    _tarjetaEgresos(turno),
                    const SizedBox(height: 14),
                    _ctaCerrarCaja(),
                  ],
                  const SizedBox(height: 18),
                  _titulo('Cortes recientes'),
                  if (_cortes.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: _decoTarjeta(),
                      child: const Text(
                        'Sin cortes registrados todavía.',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    )
                  else
                    ..._cortes.map(_tarjetaCorte),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Header limpio (sin tarjeta): título + estado del turno + pill Nube
  /// + botón de historial de cortes.
  Widget _headerCaja(TurnoCaja? turno, bool abierta) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Caja', style: AppTheme.tituloPantalla),
              const SizedBox(height: 3),
              Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: abierta ? AppTheme.mint : AppTheme.coral,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      abierta
                          ? 'Turno abierto · ${turno!.nombre} · '
                                '${_fmtHora(turno.fechaApertura)}'
                          : 'Caja · Turno cerrado',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.subtituloPantalla,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const NubePill(),
        const SizedBox(width: 8),
        SizedBox(
          width: 38,
          height: 38,
          child: OutlinedButton(
            onPressed: _mostrarHistorialCortes,
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: AppTheme.borderSubtle),
              ),
              foregroundColor: AppTheme.textSecondary,
            ),
            child: const Icon(Icons.history_rounded, size: 18),
          ),
        ),
      ],
    );
  }

  Future<void> _mostrarHistorialCortes() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceDim,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Historial de cortes', style: AppTheme.tituloTarjeta),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      if (_cortes.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Sin cortes registrados todavía.',
                            style: TextStyle(color: AppTheme.textSecondary),
                          ),
                        )
                      else
                        ..._cortes.map(_tarjetaCorte),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tarjetaCorte(CorteCaja c) {
    final ok = c.estaCuadrado;
    final color = ok ? AppTheme.mint : AppTheme.dangerText;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _decoTarjeta(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Caja ${c.cajaId} · ${_fmtFecha(c.fecha)}',
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Esperado ${CurrencyUtils.format(c.saldoEsperado)} · '
                  'Real ${CurrencyUtils.format(c.saldoReal)}',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Text(
            CurrencyUtils.format(c.diferencia),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
            ).merge(AppTheme.money),
          ),
          const SizedBox(width: 8),
          Text(
            c.estado,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _avisoCerrada() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.coralBgSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.coralBorderSoft),
      ),
      child: const Row(
        children: [
          Icon(Icons.lock_rounded, color: AppTheme.coral, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'La caja está cerrada: el POS no puede cobrar hasta abrir un '
              'turno. Ábrelo abajo con el saldo inicial del turno.',
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Única tarjeta de apertura (estado cerrado): nombre, saldo inicial
  /// y botón menta «Abrir caja».
  Widget _tarjetaAbrirTurno() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _decoTarjeta(radio: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Abrir turno', style: AppTheme.tituloTarjeta),
          const SizedBox(height: 12),
          TextField(
            controller: _nombreCtrl,
            decoration: const InputDecoration(labelText: 'Nombre de la caja'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _saldoInicialCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Saldo inicial ${CurrencyUtils.simbolo}',
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: (_procesando || _cargando) ? null : _abrir,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.mint,
              foregroundColor: AppTheme.textOnAccent,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(_procesando ? 'Abriendo…' : 'Abrir caja'),
          ),
        ],
      ),
    );
  }

  /// Hero EFECTIVO ESPERADO: inicial + ventas en efectivo − egresos en
  /// efectivo (misma convención que el corte).
  Widget _heroEfectivoEsperado(TurnoCaja turno) {
    final turnoId = turno.id;
    final asyncDesglose = turnoId == null
        ? null
        : ref.watch(desgloseMetodosTurnoProvider(turnoId));
    final desglose = asyncDesglose?.valueOrNull;
    final gastos = turnoId == null
        ? const <GastoCaja>[]
        : ref.watch(gastosTurnoProvider(turnoId)).valueOrNull ??
              const <GastoCaja>[];
    final metodos = ref.watch(metodosPagoProvider).valueOrNull ?? const [];
    int? idEfectivo;
    for (final m in metodos) {
      if (m.codigo == 'efectivo' || m.grupo == 'efectivo') {
        idEfectivo = m.id;
        break;
      }
    }
    final listo = desglose != null;
    final ventasEfec = desglose?['efectivo'] ?? 0;
    final egresosEfec = gastos
        .where((g) => idEfectivo != null && g.metodoPagoId == idEfectivo)
        .fold<double>(0, (acc, g) => acc + g.monto);
    final esperado = turno.saldoInicial + ventasEfec - egresosEfec;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _decoTarjeta(radio: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('EFECTIVO ESPERADO', style: AppTheme.labelSeccion),
          const SizedBox(height: 6),
          Text(
            listo ? CurrencyUtils.format(esperado) : '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.montoHero.copyWith(
              color: AppTheme.mint,
              fontSize: 32,
            ),
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: AppTheme.borderSubtle),
          const SizedBox(height: 12),
          Row(
            children: [
              _columnaHero(
                'Inicial',
                listo ? CurrencyUtils.format(turno.saldoInicial) : '—',
                AppTheme.textPrimary,
              ),
              _columnaHero(
                'Ventas efec.',
                listo ? '+${CurrencyUtils.format(ventasEfec)}' : '—',
                AppTheme.mint,
              ),
              _columnaHero(
                'Egresos',
                listo ? '-${CurrencyUtils.format(egresosEfec)}' : '—',
                AppTheme.coral,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _columnaHero(String label, String valor, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            valor,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: color,
            ).merge(AppTheme.money),
          ),
        ],
      ),
    );
  }

  /// Tarjeta «Por método de pago»: filas con ícono sutil + nombre +
  /// monto w600 y separadores finos.
  Widget _tarjetaPorMetodo(TurnoCaja turno) {
    final turnoId = turno.id;
    final asyncDesglose = turnoId == null
        ? null
        : ref.watch(desgloseMetodosTurnoProvider(turnoId));
    final etiquetas =
        ref.watch(etiquetasMetodoProvider).valueOrNull ??
        const <String, String>{};
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _decoTarjeta(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Por método de pago', style: AppTheme.tituloTarjeta),
          const SizedBox(height: 6),
          if (asyncDesglose == null)
            const Text(
              'Sin turno activo.',
              style: TextStyle(color: AppTheme.textSecondary),
            )
          else
            asyncDesglose.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
              ),
              error: (_, __) => const Text(
                'Sin desglose disponible.',
                style: TextStyle(color: AppTheme.textSecondary),
              ),
              data: (totales) {
                if (totales.isEmpty) {
                  return const Text(
                    'Sin ventas en este turno.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  );
                }
                final entradas = totales.entries.toList()
                  ..sort((a, b) => b.value.compareTo(a.value));
                return Column(
                  children: [
                    for (final (i, e) in entradas.indexed) ...[
                      if (i > 0)
                        Container(height: 1, color: AppTheme.borderSubtle),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Row(
                          children: [
                            Icon(
                              _iconoMetodo(e.key),
                              size: 18,
                              color: AppTheme.textMuted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                etiquetas[e.key] ?? e.key,
                                style: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            Text(
                              CurrencyUtils.format(e.value),
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.w600,
                              ).merge(AppTheme.money),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  /// Tarjeta «Egresos del turno»: chip coral «+ Registrar gasto» y
  /// filas tocables (editar) con anular al final.
  Widget _tarjetaEgresos(TurnoCaja turno) {
    final abierta = turno.estado == 'abierta';
    final turnoId = turno.id;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _decoTarjeta(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Egresos del turno', style: AppTheme.tituloTarjeta),
              ),
              if (abierta)
                InkWell(
                  onTap: () => _registrarOEditarGasto(turno),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.coralBgSoft,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppTheme.coralBorderSoft),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_rounded,
                          size: 15,
                          color: AppTheme.coral,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Registrar gasto',
                          style: TextStyle(
                            color: AppTheme.coral,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (!abierta)
            const Text(
              'Abre un turno para registrar egresos '
              '(proveedor, pasaje, servicios, retiros…).',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
            )
          else if (turnoId == null)
            const Text('—', style: TextStyle(color: AppTheme.textSecondary))
          else
            ref
                .watch(gastosTurnoProvider(turnoId))
                .when(
                  loading: () => const Text(
                    'Cargando egresos…',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                  error: (_, __) => const Text(
                    'No se pudieron cargar los egresos.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                  data: (gastos) {
                    if (gastos.isEmpty) {
                      return const Text(
                        'Sin egresos en este turno.',
                        style: TextStyle(color: AppTheme.textSecondary),
                      );
                    }
                    final metodos =
                        ref.watch(metodosPagoProvider).valueOrNull ?? const [];
                    String nombreMetodo(int? id) {
                      for (final m in metodos) {
                        if (m.id == id) return m.nombre;
                      }
                      return 'Sin clasificar';
                    }

                    final total = gastos.fold<double>(
                      0,
                      (acc, g) => acc + g.monto,
                    );
                    return Column(
                      children: [
                        for (final g in gastos)
                          InkWell(
                            onTap: () =>
                                _registrarOEditarGasto(turno, gasto: g),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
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
                                            color: AppTheme.textPrimary,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14,
                                          ),
                                        ),
                                        Text(
                                          '${GastoLocalDatasource.etiquetaCategoria(g.categoria)} · '
                                          '${nombreMetodo(g.metodoPagoId)}',
                                          style: const TextStyle(
                                            color: AppTheme.textSecondary,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '-${CurrencyUtils.format(g.monto)}',
                                    style: const TextStyle(
                                      color: AppTheme.coral,
                                      fontWeight: FontWeight.w700,
                                    ).merge(AppTheme.money),
                                  ),
                                  IconButton(
                                    tooltip: 'Anular egreso',
                                    visualDensity: VisualDensity.compact,
                                    iconSize: 18,
                                    onPressed: () => _eliminarGasto(g),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      color: AppTheme.dangerText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                        Container(height: 1, color: AppTheme.borderSubtle),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Total egresos',
                                style: TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Text(
                              CurrencyUtils.format(total),
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.w700,
                              ).merge(AppTheme.money),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
        ],
      ),
    );
  }

  /// CTA inferior de cierre: pill coral suave que abre el bottom sheet
  /// de arqueo (saldo real contado + confirmación).
  Widget _ctaCerrarCaja() {
    return FilledButton.icon(
      onPressed: _procesando ? null : _mostrarCorteSheet,
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.coralBgSoft,
        foregroundColor: AppTheme.coral,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: const BorderSide(color: AppTheme.coralBorderSoft),
        ),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      icon: const Icon(Icons.lock_rounded, size: 18),
      label: const Text('Cerrar caja y hacer corte'),
    );
  }

  Future<void> _mostrarCorteSheet() async {
    _errorCorte = null;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (ctx, setLocal) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Cerrar caja y hacer corte',
                    style: AppTheme.tituloTarjeta,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Cuenta el efectivo de la caja y confirma el arqueo. '
                    'El corte queda registrado e imprimible.',
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _saldoRealCtrl,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Saldo real contado ${CurrencyUtils.simbolo}',
                      errorText: _errorCorte,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            foregroundColor: AppTheme.textSecondary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                              side: const BorderSide(
                                color: AppTheme.borderSubtle,
                              ),
                            ),
                          ),
                          child: const Text('Cancelar'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          onPressed: _procesando
                              ? null
                              : () {
                                  final saldo = _parseDouble(
                                    _saldoRealCtrl.text,
                                  );
                                  if (saldo == null || saldo < 0) {
                                    setLocal(
                                      () => _errorCorte =
                                          'Ingresa un saldo válido',
                                    );
                                    return;
                                  }
                                  Navigator.pop(ctx);
                                  _cerrar();
                                },
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.mint,
                            foregroundColor: AppTheme.textOnAccent,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: const Text('Confirmar corte'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
