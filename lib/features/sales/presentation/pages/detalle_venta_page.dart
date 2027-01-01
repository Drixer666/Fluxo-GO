import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'; // HapticFeedback (no lo re-exporta material)
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/customers/presentation/providers/cliente_providers.dart';
import 'package:fluxo_go/features/sales/domain/entities/venta.dart';
import 'package:fluxo_go/features/sales/domain/services/esc_pos_ticket.dart';
import 'package:fluxo_go/features/sales/domain/services/ticket_generator.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/features/settings/presentation/providers/impresora_providers.dart';
import 'package:fluxo_go/features/settings/presentation/providers/metodos_pago_providers.dart';
import 'package:fluxo_go/features/settings/presentation/providers/negocio_providers.dart';
import 'package:fluxo_go/features/users/presentation/providers/usuario_providers.dart';
import 'package:fluxo_go/features/users/presentation/widgets/pin_dialog.dart';
import 'package:share_plus/share_plus.dart';
import 'package:fluxo_go/core/animation/app_background.dart';

/// Detalle completo de una venta (ruta `/ventas/:folio`).
///
/// Muestra ítems, pagos con su estado de verificación, totales,
/// cliente, quién la registró y —si fue anulada— la traza completa
/// (motivo, fecha y quién anuló). Incluye compartir ticket y la
/// acción de anulación protegida con administrador.
class DetalleVentaPage extends ConsumerStatefulWidget {
  final String folio;

  const DetalleVentaPage({super.key, required this.folio});

  @override
  ConsumerState<DetalleVentaPage> createState() => _DetalleVentaPageState();
}

class _DetalleVentaPageState extends ConsumerState<DetalleVentaPage> {
  Venta? _venta;
  String? _nombreCajero;
  String? _nombreCliente;
  String? _nombreAnulador;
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

  Future<void> _mostrarError(String message) async {
    _snack(message);
    await ref.read(soundFeedbackProvider).error();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final venta =
          await ref.read(obtenerVentaPorFolioProvider).call(widget.folio);
      if (!mounted) return;
      if (venta == null) {
        setState(() {
          _cargando = false;
          _error = 'No se encontró la venta ${widget.folio}';
        });
        return;
      }

      // Nombres tolerantes: datos viejos pueden referenciar ids inexistentes.
      String? cajero;
      try {
        final u =
            await ref.read(obtenerUsuarioPorIdProvider).call(venta.usuarioId);
        cajero = u?.username;
      } on Exception {
        cajero = null;
      }

      String? cliente;
      if (venta.clienteId != null) {
        try {
          final c = await ref
              .read(obtenerClientePorIdProvider)
              .call(venta.clienteId!);
          cliente = c?.nombre;
        } on Exception {
          cliente = null;
        }
      }

      String? anulador;
      if (venta.anuladaPorId != null) {
        try {
          final u = await ref
              .read(obtenerUsuarioPorIdProvider)
              .call(venta.anuladaPorId!);
          anulador = u?.username;
        } on Exception {
          anulador = null;
        }
      }

      if (!mounted) return;
      setState(() {
        _venta = venta;
        _nombreCajero = cajero ?? 'ID ${venta.usuarioId}';
        _nombreCliente = cliente;
        _nombreAnulador = anulador ??
            (venta.anuladaPorId != null ? 'ID ${venta.anuladaPorId}' : null);
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'Error cargando la venta: $e';
      });
    }
  }

  /// Imprime el ticket en la térmica configurada (Fase 2.3).
  Future<void> _imprimirTermico() async {
    final venta = _venta;
    if (venta == null) return;
    final servicio = ref.read(impresoraTermicaServiceProvider);
    final cfg = await servicio.leerConfig();
    if (cfg == null) {
      _snack('Configura una impresora térmica en Ajustes.');
      return;
    }
    final negocio = ref.read(negocioConfigProvider).valueOrNull;
    try {
      HapticFeedback.lightImpact();
      final bytes =
          await EscPosTicketBuilder(anchoMm: cfg.anchoMm).buildVenta(
        venta: venta,
        nombreNegocio: negocio?.nombre,
        telefonoNegocio: negocio?.telefono,
        logoRuta: negocio?.logoRuta,
        etiquetasMetodo: ref.read(etiquetasMetodoProvider).valueOrNull,
      );
      await servicio.imprimir(bytes, cfg);
      if (mounted) _snack('Ticket enviado a la impresora.');
    } on AppException catch (e) {
      if (mounted) _snack(e.message);
    } catch (e) {
      if (mounted) _snack('No se pudo imprimir: $e');
    }
  }

  Future<void> _compartir() async {
    final venta = _venta;
    if (venta == null) return;
    final negocioTicket = ref.read(negocioConfigProvider).valueOrNull;
    final ticket = TicketGenerator.generar(
      venta: venta,
      nombreCliente: _nombreCliente,
      nombreCajero: _nombreCajero,
      nombreNegocio: negocioTicket?.nombre,
      telefonoNegocio: negocioTicket?.telefono,
      etiquetasMetodo: ref.read(etiquetasMetodoProvider).valueOrNull,
    );
    try {
      HapticFeedback.lightImpact();
      await Share.share(
        ticket,
        subject: 'Comprobante ${venta.folio} — Fluxo GO',
      );
    } catch (e) {
      _snack('No se pudo compartir: $e');
    }
  }

  Future<void> _anular() async {
    final venta = _venta;
    if (venta == null || venta.id == null) return;

    // 1. Gate: solo administrador autenticado.
    final autorizada = await requerirAutorizacion(
      context,
      ref,
      motivo: 'Anular venta ${venta.folio} — requiere administrador',
      soloAdmin: true,
    );
    if (!autorizada || !mounted) return;

    // 2. Motivo breve y obligatorio.
    final motivo = await showDialog<String>(
      context: context,
      builder: (_) => const _MotivoAnulacionDialog(),
    );
    if (motivo == null || !mounted) return;

    // 3. Anulación atómica (stock + caja + fiados + traza).
    final adminId = ref.read(usuarioSesionProvider)?.usuario.id;
    if (adminId == null) {
      _snack('Sesión de administrador no disponible');
      return;
    }
    try {
      await ref.read(anularVentaProvider).call(
            ventaId: venta.id!,
            motivo: motivo,
            usuarioId: adminId,
          );
      await ref.read(soundFeedbackProvider).success();
      HapticFeedback.mediumImpact();
      ref.read(historialRefreshProvider.notifier).state++;
      _snack(
        'Venta ${venta.folio} anulada: stock devuelto, caja y fiado '
        'revertidos.',
      );
      await _cargar();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error anulando la venta: $e');
    }
  }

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
          Expanded(child: Text(izq, style: const TextStyle(color: Colors.white70))),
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

  @override
  Widget build(BuildContext context) {
    final venta = _venta;

    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: Column(
              children: [
                // --- Encabezado con volver ---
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
                      Expanded(
                        child: Text(
                          venta?.folio ?? widget.folio,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (venta != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: venta.estaAnulada
                                ? AppTheme.accentDanger.withValues(alpha: 0.25)
                                : AppTheme.accentGreen.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            venta.estaAnulada ? 'ANULADA' : 'VIGENTE',
                            style: TextStyle(
                              color: venta.estaAnulada
                                  ? AppTheme.accentDanger
                                  : AppTheme.accentGreen,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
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
                          : venta == null
                              ? const SizedBox.shrink()
                              : SingleChildScrollView(
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      // --- Traza de anulación ---
                                      if (venta.estaAnulada) ...[
                                        GlassCard(
                                          color: const Color(0x33FF5252),
                                          borderColor:
                                              AppTheme.borderDanger,
                                          borderWidth: 1.5,
                                          child: Padding(
                                            padding: const EdgeInsets.all(14),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                _titulo('Venta anulada'),
                                                _fila(
                                                  'Motivo',
                                                  venta.motivoAnulacion ??
                                                      '—',
                                                ),
                                                _fila(
                                                  'Fecha',
                                                  venta.fechaAnulacion != null
                                                      ? '${venta.fechaAnulacion!.day}/'
                                                          '${venta.fechaAnulacion!.month}/'
                                                          '${venta.fechaAnulacion!.year} '
                                                          '${venta.fechaAnulacion!.hour.toString().padLeft(2, '0')}:'
                                                          '${venta.fechaAnulacion!.minute.toString().padLeft(2, '0')}'
                                                      : '—',
                                                ),
                                                _fila(
                                                  'Anuló',
                                                  _nombreAnulador ?? '—',
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                      ],

                                      // --- Ítems ---
                                      GlassCard(
                                        child: Padding(
                                          padding: const EdgeInsets.all(14),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              _titulo(
                                                'Productos (${venta.items.length})',
                                              ),
                                              ...venta.items.map(
                                                (item) => Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                          vertical: 3),
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: Text(
                                                          '${item.cantidad} x '
                                                          '${item.nombreSnapshot}'
                                                          '${item.stockNegativo ? '  ⚠' : ''}',
                                                          style: TextStyle(
                                                            color: item.stockNegativo
                                                                ? AppTheme.accentDanger
                                                                : Colors.white70,
                                                          ),
                                                        ),
                                                      ),
                                                      Text(
                                                        CurrencyUtils.format(
                                                            item.subtotal),
                                                        style:
                                                            const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 14),

                                      // --- Pagos ---
                                      GlassCard(
                                        child: Padding(
                                          padding: const EdgeInsets.all(14),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              _titulo('Pagos'),
                                              if (venta.pagos.isEmpty)
                                                const Text(
                                                  'Sin pagos registrados '
                                                  '(fiado 100%).',
                                                  style: TextStyle(
                                                      color: Colors.white70),
                                                )
                                              else
                                                ...venta.pagos.map((pago) {
                                                  final esDigital = const [
                                                    'yape',
                                                    'plin',
                                                    'tarjeta',
                                                    'transferencia',
                                                  ].contains(pago.metodoCodigo);
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                            vertical: 3),
                                                    child: Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            TicketGenerator
                                                                .etiquetaMetodo(
                                                              pago.metodoCodigo,
                                                            ) +
                                                                (pago.referencia !=
                                                                        null &&
                                                                    pago.referencia!
                                                                        .isNotEmpty
                                                                ? ' · ${pago.referencia}'
                                                                : ''),
                                                            style: const TextStyle(
                                                                color: Colors
                                                                    .white70),
                                                          ),
                                                        ),
                                                        if (esDigital)
                                                          Container(
                                                            margin:
                                                                const EdgeInsets.only(
                                                                    right: 8),
                                                            padding:
                                                                const EdgeInsets
                                                                        .symmetric(
                                                                    horizontal:
                                                                        8,
                                                                    vertical:
                                                                        2),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: pago.estadoVerificacion ==
                                                                          'verificado'
                                                                  ? AppTheme.accentGreen
                                                                      .withValues(alpha: 0.2)
                                                                  : pago.estadoVerificacion ==
                                                                          'rechazado'
                                                                  ? AppTheme.accentDanger
                                                                      .withValues(alpha: 0.2)
                                                                  : Colors
                                                                      .white12,
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                      12),
                                                            ),
                                                            child: Text(
                                                              pago.estadoVerificacion,
                                                              style: TextStyle(
                                                                fontSize: 11,
                                                                color: pago.estadoVerificacion ==
                                                                            'verificado'
                                                                    ? AppTheme.accentGreen
                                                                    : pago.estadoVerificacion ==
                                                                            'rechazado'
                                                                    ? AppTheme.accentDanger
                                                                    : Colors.white70,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                          ),
                                                        Text(
                                                          CurrencyUtils.format(
                                                              pago.monto),
                                                          style: const TextStyle(
                                                            color: Colors.white,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                }),
                                              if (venta.vuelto > 0)
                                                _fila(
                                                  'Vuelto',
                                                  CurrencyUtils.format(
                                                      venta.vuelto),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 14),

                                      // --- Totales ---
                                      GlassCard(
                                        child: Padding(
                                          padding: const EdgeInsets.all(14),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              _titulo('Totales'),
                                              _fila('Subtotal',
                                                  CurrencyUtils.format(venta.subtotal)),
                                              if (venta.descuento > 0)
                                                _fila('Descuento',
                                                    '-${CurrencyUtils.format(venta.descuento)}'),
                                              _fila(
                                                'TOTAL',
                                                CurrencyUtils.format(venta.total),
                                                colorDer: AppTheme.accentGreen,
                                              ),
                                              _fila('Pagado',
                                                  CurrencyUtils.format(venta.montoPagado)),
                                              if (venta.tieneSaldoPendiente)
                                                _fila(
                                                  'Saldo pendiente',
                                                  CurrencyUtils.format(
                                                      venta.saldoPendiente),
                                                  colorDer: AppTheme.accentDanger,
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 14),

                                      // --- Información ---
                                      GlassCard(
                                        child: Padding(
                                          padding: const EdgeInsets.all(14),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              _titulo('Información'),
                                              _fila('Fecha',
                                                  '${venta.fecha.day}/${venta.fecha.month}/${venta.fecha.year} '
                                                  '${venta.fecha.hour.toString().padLeft(2, '0')}:'
                                                  '${venta.fecha.minute.toString().padLeft(2, '0')}'),
                                              _fila('Tipo', venta.tipo),
                                              if (_nombreCliente != null)
                                                _fila('Cliente', _nombreCliente!),
                                              _fila('Registró', _nombreCajero ?? '—'),
                                              _fila('Caja', 'ID ${venta.cajaId}'),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 18),

                                      // --- Acciones ---
                                      SizedBox(
                                        height: 48,
                                        child: GlassButton(
                                          onPressed: _imprimirTermico,
                                          color: AppTheme.accentGreen,
                                          child: const Text(
                                            'Imprimir ticket',
                                            style: TextStyle(
                                              color: Colors.black,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        height: 48,
                                        child: GlassButton(
                                          onPressed: _compartir,
                                          color: AppTheme.accentCyan,
                                          child: const Text(
                                            'Compartir ticket',
                                            style: TextStyle(
                                              color: Colors.black,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (!venta.estaAnulada) ...[
                                        const SizedBox(height: 10),
                                        SizedBox(
                                          height: 48,
                                          child: GlassButton(
                                            onPressed: _anular,
                                            color: AppTheme.accentDanger,
                                            child: const Text(
                                              'Anular venta (admin)',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 24),
                                    ],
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

/// Diálogo de motivo de anulación (mínimo 3 caracteres).
class _MotivoAnulacionDialog extends StatefulWidget {
  const _MotivoAnulacionDialog();

  @override
  State<_MotivoAnulacionDialog> createState() =>
      _MotivoAnulacionDialogState();
}

class _MotivoAnulacionDialogState extends State<_MotivoAnulacionDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _confirmar() {
    final motivo = _ctrl.text.trim();
    if (motivo.length < 3) {
      setState(() => _error = 'El motivo debe tener al menos 3 caracteres');
      return;
    }
    Navigator.of(context).pop(motivo);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Anular venta'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'La venta se marcará como ANULADA (no se borra): el stock '
              'se devuelve, la caja y el fiado se revierten, y queda '
              'registrado quién y por qué.',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Motivo (breve)',
                counterText: '',
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(color: AppTheme.accentDanger),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: _confirmar,
          child: const Text(
            'Anular',
            style: TextStyle(color: AppTheme.accentDanger),
          ),
        ),
      ],
    );
  }
}
