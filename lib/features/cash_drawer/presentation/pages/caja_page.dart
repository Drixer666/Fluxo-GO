import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/corte_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/turno_caja.dart';
import 'package:fluxo_go/features/cash_drawer/presentation/providers/caja_providers.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';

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
  final _usuarioCtrl = TextEditingController(text: '1');
  final _saldoInicialCtrl = TextEditingController(text: '0');
  final _saldoRealCtrl = TextEditingController();

  TurnoCaja? _turno;
  List<CorteCaja> _cortes = const [];
  bool _cargando = false;
  bool _procesando = false;

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _usuarioCtrl.dispose();
    _saldoInicialCtrl.dispose();
    _saldoRealCtrl.dispose();
    super.dispose();
  }

  double? _parseDouble(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  int? _parseInt(String text) => int.tryParse(text.trim());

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
    final usuarioId = _parseInt(_usuarioCtrl.text);
    final saldoInicial = _parseDouble(_saldoInicialCtrl.text);
    if (usuarioId == null || usuarioId <= 0) {
      await _mostrarError('Ingresa un usuario válido (ID mayor a 0)');
      return;
    }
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
            'Esperado: ${CurrencyUtils.format(corte.saldoEsperado)}\n'
            'Real: ${CurrencyUtils.format(corte.saldoReal)}\n'
            'Diferencia: ${CurrencyUtils.format(corte.diferencia)}',
          ),
          actions: [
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
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF06110C),
                  Color(0xFF0A0A0C),
                  Color(0xFF06161A),
                ],
              ),
            ),
            child: SizedBox.expand(),
          ),
          const Positioned(
            top: -90,
            left: -70,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [Color(0x3300F2FF), Color(0x0000F2FF)],
                ),
              ),
              child: SizedBox(width: 280, height: 280),
            ),
          ),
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
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _usuarioCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Usuario ID',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _saldoInicialCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  decoration: const InputDecoration(
                                    labelText: 'Saldo inicial S/',
                                  ),
                                ),
                              ),
                            ],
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
                            decoration: const InputDecoration(
                              labelText: 'Saldo real contado S/',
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
