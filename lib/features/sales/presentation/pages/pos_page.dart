import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'; // HapticFeedback (no lo re-exporta material)
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/animation/motion_prefs.dart';
import 'package:fluxo_go/features/sales/presentation/widgets/m3_pos_widgets.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/barcode/presentation/providers/barcode_providers.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/turno_caja.dart';
import 'package:fluxo_go/features/customers/domain/entities/cliente.dart'
    as domain;
import 'package:fluxo_go/features/customers/presentation/providers/cliente_providers.dart';
import 'package:fluxo_go/features/cash_drawer/presentation/providers/caja_providers.dart';
import 'package:fluxo_go/features/products/presentation/providers/producto_providers.dart';
import 'package:fluxo_go/app/branch_ticker.dart';
import 'package:fluxo_go/features/sales/domain/entities/carrito_pausado.dart';
import 'package:fluxo_go/features/sales/domain/entities/venta.dart';
import 'package:fluxo_go/features/sales/domain/services/esc_pos_ticket.dart';
import 'package:fluxo_go/features/sales/domain/services/lector_hid.dart';
import 'package:fluxo_go/features/sales/domain/services/ticket_generator.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/features/settings/domain/entities/metodo_pago.dart';
import 'package:fluxo_go/features/settings/data/services/impresora_termica_service.dart';
import 'package:fluxo_go/features/settings/presentation/providers/impresora_providers.dart';
import 'package:fluxo_go/features/settings/presentation/providers/metodos_pago_providers.dart';
import 'package:fluxo_go/features/settings/presentation/providers/negocio_providers.dart';
import 'package:fluxo_go/features/users/presentation/providers/usuario_providers.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:fluxo_go/core/animation/app_background.dart';

/// Pantalla de punto de venta (POS).
///
/// Conectada a los casos de uso de ventas:
/// - `RegistrarVenta` al cobrar (transacción ACID en la capa data).
/// - `ListarVentas` para el listado de recientes.
/// - `ObtenerVentaPorFolio` para la búsqueda por folio.
///
/// El stock negativo se alerta en la UI y con sonido al cobrar, pero
/// **nunca bloquea** el cobro.
class PosPage extends ConsumerStatefulWidget {
  const PosPage({super.key});

  @override
  ConsumerState<PosPage> createState() => _PosPageState();
}

class _PosPageState extends ConsumerState<PosPage> {
  final _productoIdCtrl = TextEditingController();
  final _codigoCtrl = TextEditingController();
  final _nombreCtrl = TextEditingController();
  final _precioCtrl = TextEditingController();
  final _cantidadCtrl = TextEditingController(text: '1');
  final _stockCtrl = TextEditingController();
  final _descuentoCtrl = TextEditingController(text: '0');
  final _recibidoCtrl = TextEditingController();
  final _referenciaCtrl = TextEditingController();
  final _buscarClienteCtrl = TextEditingController();
  final _nombreClienteCtrl = TextEditingController();
  final _telefonoClienteCtrl = TextEditingController();
  domain.Cliente? _clienteSeleccionado;
  String _busquedaClienteQuery = '';
  final _pagoInicialCtrl = TextEditingController();
  final _mixtoEfectivoCtrl = TextEditingController();
  final _mixtoDigitalCtrl = TextEditingController();
  final _busquedaCtrl = TextEditingController();
  final ValueNotifier<String> _busquedaQueryN = ValueNotifier('');
  String get _busquedaQuery => _busquedaQueryN.value;

  /// Chip de filtro activo (Fase 3.2): 'todos' | 'favoritos' | '<categoriaId>'.
  String _chipSel = 'todos';
  final _manualFocus = FocusNode();
  String? _estadoCajaTexto;

  // Fase 6.4 — escáner HID global: foco del buscador (guarda anti-
  // interferencia), buffer de teclas y snapshot de teclas presionadas.
  final _busquedaFocus = FocusNode();
  final _lectorHid = LectorHidScanner();
  Set<LogicalKeyboardKey> _teclasPrevias = const {};

  @override
  void initState() {
    super.initState();
    // Fase 6.4 — escáner HID global: eventos de teclado físico a nivel
    // de pantalla (ver _teclaFisicaGlobal).
    HardwareKeyboard.instance.addListener(_teclaFisicaGlobal);
    _teclasPrevias = Set.of(HardwareKeyboard.instance.keysPressed);
    // Medio predeterminado configurado (Fase 2): preselecciona el método
    // del POS si el carrito está vacío y aún está el default 'efectivo'.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final metodos = await ref.read(metodosActivosProvider.future);
        if (!mounted) return;
        MetodoPago? pred;
        for (final m in metodos) {
          if (m.esPredeterminado) {
            pred = m;
            break;
          }
        }
        final estado = ref.read(posCartProvider);
        if (pred != null &&
            estado.lines.isEmpty &&
            estado.metodoPago == 'efectivo') {
          ref.read(posCartProvider.notifier).setMetodoPago(pred.codigo);
        }
      } catch (_) {
        // Sin catálogo de medios: se conserva el default clásico.
      }
    });
  }

  @override
  void dispose() {
    _productoIdCtrl.dispose();
    _codigoCtrl.dispose();
    _nombreCtrl.dispose();
    _precioCtrl.dispose();
    _cantidadCtrl.dispose();
    _stockCtrl.dispose();
    _descuentoCtrl.dispose();
    _recibidoCtrl.dispose();
    _referenciaCtrl.dispose();
    _buscarClienteCtrl.dispose();
    _nombreClienteCtrl.dispose();
    _telefonoClienteCtrl.dispose();
    _pagoInicialCtrl.dispose();
    _mixtoEfectivoCtrl.dispose();
    _mixtoDigitalCtrl.dispose();
    _busquedaCtrl.dispose();
    _busquedaQueryN.dispose();
    _manualFocus.dispose();
    _busquedaFocus.dispose();
    HardwareKeyboard.instance.removeListener(_teclaFisicaGlobal);
    super.dispose();
  }

  double? _parseDouble(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  int? _parseInt(String text) => int.tryParse(text.trim());

  String _fmtCantidad(double valor) => CurrencyUtils.cantidad(valor);

  /// Cantidad exacta tecleada (Fase 3): clave para fraccionados
  /// (0.5, 1.25…) que el stepper no alcanza con pasos de 0.25.
  Future<void> _editarCantidadExacta(
    CartLine line,
    PosCartNotifier notifier,
  ) async {
    final ctrl = TextEditingController(text: _fmtCantidad(line.cantidad));
    final valor = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cantidad — ${line.nombre}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText:
                'Cantidad${line.permiteDecimales ? ' (${line.unidadMedida})' : ''}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              ctx,
              double.tryParse(ctrl.text.trim().replaceAll(',', '.')),
            ),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (valor == null || valor <= 0) return;
    notifier.setCantidad(line.productoId, valor);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _mostrarError(String message) {
    _snack(message);
    ref.read(soundFeedbackProvider).error();
  }

  void _agregarProducto() {
    final productoId = _parseInt(_productoIdCtrl.text);
    final nombre = _nombreCtrl.text.trim();
    final precio = _parseDouble(_precioCtrl.text);
    final cantidad = _parseDouble(_cantidadCtrl.text) ?? 1;
    final stockTexto = _stockCtrl.text.trim();
    final stock = stockTexto.isEmpty ? null : _parseDouble(stockTexto);

    if (productoId == null || productoId <= 0) {
      _mostrarError('Ingresa un ID de producto válido (según catálogo)');
      return;
    }
    if (nombre.isEmpty) {
      _mostrarError('Ingresa el nombre del producto');
      return;
    }
    if (precio == null || precio < 0) {
      _mostrarError('Ingresa un precio válido');
      return;
    }
    if (cantidad <= 0) {
      _mostrarError('La cantidad debe ser mayor a 0');
      return;
    }
    if (stockTexto.isNotEmpty && stock == null) {
      _mostrarError('El stock debe ser un número válido o dejarse vacío');
      return;
    }

    final codigo = _codigoCtrl.text.trim();
    ref
        .read(posCartProvider.notifier)
        .addLine(
          CartLine(
            productoId: productoId,
            codigoBarras: codigo.isEmpty ? null : codigo,
            nombre: nombre,
            precioUnitario: precio,
            cantidad: cantidad,
            stockDisponible: stock,
          ),
        );

    _productoIdCtrl.clear();
    _codigoCtrl.clear();
    _nombreCtrl.clear();
    _precioCtrl.clear();
    _stockCtrl.clear();
    _cantidadCtrl.text = '1';
  }

  void _limpiarCobroControllers() {
    _descuentoCtrl.text = '0';
    _recibidoCtrl.clear();
    _referenciaCtrl.clear();
    _buscarClienteCtrl.clear();
    _nombreClienteCtrl.clear();
    _telefonoClienteCtrl.clear();
    if (mounted) {
      setState(() {
        _clienteSeleccionado = null;
        _busquedaClienteQuery = '';
      });
    }
    _pagoInicialCtrl.clear();
    _mixtoEfectivoCtrl.clear();
    _mixtoDigitalCtrl.clear();
  }

  Future<void> _verificarCaja() async {
    try {
      final turno = await ref.read(obtenerCajaActivaProvider).call();
      if (!mounted) return;
      if (turno == null) {
        setState(() => _estadoCajaTexto = 'SIN CAJA ABIERTA');
        _mostrarError(
          'No hay caja abierta. Abre un turno en la pantalla de Caja.',
        );
      } else {
        setState(
          () => _estadoCajaTexto =
              'CAJA ABIERTA · ${turno.nombre} · '
              '${CurrencyUtils.format(turno.saldoActual)}',
        );
        _snack(
          'Caja abierta: ${turno.nombre} · '
          'Saldo ${CurrencyUtils.format(turno.saldoActual)}',
        );
      }
    } on AppException catch (e) {
      if (mounted) _mostrarError(e.message);
    } catch (e) {
      if (mounted) _mostrarError('No se pudo verificar la caja: $e');
    }
  }

  Future<void> _autoguardarCliente() async {
    final telefonoTexto = _telefonoClienteCtrl.text.trim();
    try {
      final cliente = await ref
          .read(autoguardarClienteProvider)
          .call(
            nombre: _nombreClienteCtrl.text,
            telefono: telefonoTexto.isEmpty ? null : telefonoTexto,
          );
      if (!mounted) return;
      setState(() => _clienteSeleccionado = cliente);
      await ref.read(soundFeedbackProvider).success();
      _snack('Cliente listo: ${cliente.nombre} (id ${cliente.id})');
    } on AppException catch (e) {
      if (mounted) _mostrarError(e.message);
    } catch (e) {
      if (mounted) _mostrarError('No se pudo autoguardar el cliente: $e');
    }
  }

  /// Selector de cliente para fiado/mixto. Solo se construye (y consulta
  /// la BD) cuando el método de pago activo lo requiere.
  Widget _selectorCliente() {
    final seleccionado = _clienteSeleccionado;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _buscarClienteCtrl,
          decoration: const InputDecoration(
            labelText: 'Buscar cliente (nombre o teléfono)',
            prefixIcon: Icon(
              Icons.person_search_rounded,
              color: AppTheme.accentCyan,
            ),
          ),
          onChanged: (v) => setState(() => _busquedaClienteQuery = v.trim()),
        ),
        const SizedBox(height: 8),
        if (seleccionado != null)
          GlassCard(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  const Icon(Icons.person_rounded, color: AppTheme.accentGreen),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          seleccionado.nombre,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${seleccionado.telefono ?? 'Sin teléfono'} · '
                          'Deuda ${CurrencyUtils.format(seleccionado.deudaTotal)}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () =>
                        setState(() => _clienteSeleccionado = null),
                    icon: const Icon(Icons.close, color: AppTheme.accentDanger),
                  ),
                ],
              ),
            ),
          )
        else if (_busquedaClienteQuery.isEmpty)
          const Text(
            'Busca y toca un cliente, o autoguardalo abajo.',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          )
        else
          _resultadosClientes(),
        const SizedBox(height: 12),
        const Text(
          '¿Cliente nuevo? Autoguardar por teléfono:',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _nombreClienteCtrl,
                decoration: const InputDecoration(labelText: 'Nombre'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _telefonoClienteCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Teléfono'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 42,
          child: GlassButton(
            onPressed: _autoguardarCliente,
            color: AppTheme.accentCyan,
            child: const Text(
              'Autoguardar cliente',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _resultadosClientes() {
    final resultados = ref.watch(
      busquedaClientesProvider(_busquedaClienteQuery),
    );
    return resultados.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (e, _) => Text(
        'No se pudo buscar clientes: $e',
        style: const TextStyle(color: AppTheme.accentDanger, fontSize: 13),
      ),
      data: (clientes) {
        if (clientes.isEmpty) {
          return const Text(
            'Sin resultados. Autoguardalo con el formulario de abajo.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          );
        }
        return Column(
          children: clientes.take(8).map((c) {
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.person_outline,
                color: AppTheme.accentCyan,
              ),
              title: Text(
                c.nombre,
                style: const TextStyle(color: Colors.white),
              ),
              subtitle: Text(
                '${c.telefono ?? 'Sin teléfono'} · '
                'Deuda ${CurrencyUtils.format(c.deudaTotal)}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              onTap: () => setState(() => _clienteSeleccionado = c),
            );
          }).toList(),
        );
      },
    );
  }

  Future<void> _cobrar() async {
    final notifier = ref.read(posCartProvider.notifier);
    final estadoPrevio = ref.read(posCartProvider);

    // El turno activo manda: sin caja abierta no se cobra.
    final TurnoCaja? turno;
    try {
      turno = await ref.read(obtenerCajaActivaProvider).call();
    } on AppException catch (e) {
      _mostrarError(e.message);
      return;
    } catch (e) {
      _mostrarError('No se pudo verificar la caja activa: $e');
      return;
    }
    if (!mounted) return;
    if (turno == null) {
      _mostrarError(
        'No hay caja abierta. Abre un turno en la pantalla de Caja '
        'antes de cobrar.',
      );
      return;
    }

    final turnoId = turno.id;
    if (turnoId == null) {
      _mostrarError('El turno de caja activo no tiene un ID válido');
      return;
    }
    final turnoUsuarioId = turno.usuarioId;

    final clienteIdFiado = _clienteSeleccionado?.id;

    final venta = (() {
      try {
        return notifier.buildVenta(
          cajaId: turnoId,
          usuarioId: turnoUsuarioId,
          clienteId: clienteIdFiado,
        );
      } on AppException catch (e) {
        _mostrarError(e.message);
        return null;
      }
    })();
    if (venta == null) return;

    notifier.setSubmitting(true);
    try {
      final folio = await ref.read(registrarVentaProvider).call(venta);
      if (!mounted) return;

      final sound = ref.read(soundFeedbackProvider);
      if (estadoPrevio.tieneStockNegativo) {
        await sound.alert();
        HapticFeedback.heavyImpact();
      } else {
        await sound.success();
        HapticFeedback.mediumImpact();
      }

      notifier.clearCart();
      _limpiarCobroControllers();

      if (!mounted) return;
      final nombreCajero = await _nombreUsuario(turnoUsuarioId);
      if (!mounted) return;
      final negocioTicket = ref.read(negocioConfigProvider).valueOrNull;
      final ticket = TicketGenerator.generar(
        venta: venta,
        nombreCliente: _clienteSeleccionado?.nombre,
        nombreCajero: nombreCajero,
        nombreCaja: turno.nombre,
        nombreNegocio: negocioTicket?.nombre,
        telefonoNegocio: negocioTicket?.telefono,
        etiquetasMetodo: ref.read(etiquetasMetodoProvider).valueOrNull,
      );
      // Fase 6.3 — modo supermercado: con "Auto-imprimir al cobrar"
      // activo y una impresora configurada, el ticket sale DIRECTO a la
      // impresora (sin diálogo ni permisos extra). Si falla, la venta
      // queda intacta: aviso breve y reimpresión desde el historial.
      final cfgImpresora = await ref
          .read(impresoraTermicaServiceProvider)
          .leerConfig();
      if (cfgImpresora != null && cfgImpresora.autoImprimir) {
        await _imprimirAuto(venta, cfgImpresora);
        return;
      }
      await _mostrarDialogoTicket(
        folio: folio,
        ticket: ticket,
        venta: venta,
        stockNegativo: estadoPrevio.tieneStockNegativo,
      );
    } on AppException catch (e) {
      if (mounted) _mostrarError(e.message);
    } catch (e) {
      if (mounted) _mostrarError('Error al registrar la venta: $e');
    } finally {
      if (mounted) notifier.setSubmitting(false);
    }
  }

  /// Diálogo con el comprobante (texto monoespaciado) y botón
  /// «Compartir» vía share_plus. Usado al cobrar y desde recientes.
  /// Entrada del diálogo de comprobante: escala + fade sutiles,
  /// sincronizados con el sonido/háptico del cobro (Paso 14).
  /// Estático si el movimiento está reducido (sistema o in-app).
  Widget _entradaDialogo(Widget child) {
    final mq = MediaQuery.maybeOf(context);
    final reduce = (mq?.disableAnimations ?? false) || MotionPrefs.reduceMotion;
    if (reduce) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      // Solo fade (Paso 21): sin Transform.scale sobre contenido
      // tocable (hit-test sigue a la matriz; mejor no arriesgar).
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: child,
    );
  }

  /// Auto-impresión al cobrar (Fase 6.3): sin diálogo ni confirmación.
  /// Nunca lanza — si la impresora está apagada o fuera de rango, aviso
  /// breve no intrusivo y la venta NO se ve afectada (reimprimible
  /// desde el detalle del historial de ventas).
  Future<void> _imprimirAuto(Venta venta, ImpresoraConfig cfg) async {
    final servicio = ref.read(impresoraTermicaServiceProvider);
    final negocio = ref.read(negocioConfigProvider).valueOrNull;
    try {
      final bytes = await EscPosTicketBuilder(anchoMm: cfg.anchoMm).buildVenta(
        venta: venta,
        nombreNegocio: negocio?.nombre,
        telefonoNegocio: negocio?.telefono,
        logoRuta: negocio?.logoRuta,
        etiquetasMetodo: ref.read(etiquetasMetodoProvider).valueOrNull,
      );
      await servicio.imprimir(bytes, cfg);
      // Éxito silencioso (modo supermercado): el cobro ya sonó.
    } catch (e) {
      if (mounted) {
        _snack(
          'No se pudo imprimir el ticket (¿impresora apagada o fuera de '
          'rango?). La venta quedó registrada; reimprime desde el '
          'historial.',
        );
      }
    }
  }

  /// Imprime el ticket en la térmica configurada (Fase 2.3).
  Future<void> _imprimirTermico(Venta venta) async {
    final servicio = ref.read(impresoraTermicaServiceProvider);
    final cfg = await servicio.leerConfig();
    if (cfg == null) {
      _snack('Configura una impresora térmica en Ajustes.');
      return;
    }
    final negocio = ref.read(negocioConfigProvider).valueOrNull;
    try {
      final bytes = await EscPosTicketBuilder(anchoMm: cfg.anchoMm).buildVenta(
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

  Future<void> _mostrarDialogoTicket({
    required String folio,
    required String ticket,
    required Venta venta,
    bool stockNegativo = false,
  }) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Venta registrada'),
        content: _entradaDialogo(
          SizedBox(
            width: 340,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SelectableText(
                    ticket,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      height: 1.35,
                    ),
                  ),
                  if (stockNegativo) ...[
                    const SizedBox(height: 10),
                    const Text(
                      '⚠ Stock negativo en al menos una línea (no '
                      'bloqueante). Regulariza el inventario.',
                      style: TextStyle(
                        color: AppTheme.accentDanger,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => _imprimirTermico(venta),
            icon: const Icon(Icons.print_rounded),
            label: const Text('Imprimir'),
          ),
          TextButton.icon(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              try {
                HapticFeedback.lightImpact();
                await Share.share(
                  ticket,
                  subject: 'Comprobante $folio — Fluxo GO',
                );
              } catch (e) {
                if (mounted) _snack('No se pudo compartir: $e');
              }
            },
            icon: const Icon(Icons.share_rounded),
            label: const Text('Compartir'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  /// Nombre del usuario para el ticket; tolerante a datos viejos
  /// (usuarioId sin fila correspondiente).
  Future<String> _nombreUsuario(int usuarioId) async {
    try {
      final usuario = await ref
          .read(obtenerUsuarioPorIdProvider)
          .call(usuarioId);
      return usuario?.username ?? 'ID $usuarioId';
    } on Exception {
      return 'ID $usuarioId';
    }
  }

  /// Ticket de una venta ya registrada (toca un recent del historial).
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

  /// Resultados de búsqueda en catálogo. Solo se invoca (y por tanto solo
  /// se consulta la BD) cuando el texto de búsqueda no está vacío.
  /// Escanea con cámara y agrega el producto si el código es exacto.
  /// Cancelar el escaneo (null) no muestra error.
  Future<void> _escanearCamara() async {
    try {
      final codigo = await ref
          .read(barcodeScannerServiceProvider)
          .escanearConCamara();
      if (codigo == null || !mounted) return;
      await _buscarExactoOCatalogo(codigo);
    } on AppException catch (e) {
      if (mounted) _mostrarError(e.message);
    }
  }

  /// Búsqueda exacta por código (lector HID al dar Enter o cámara):
  /// si existe, lo agrega directo al carrito; si no, deja la búsqueda
  /// parcial visible en los resultados del buscador.
  Future<void> _buscarExactoOCatalogo(String codigoCrudo) async {
    final codigo = codigoCrudo.trim();
    if (codigo.isEmpty) return;

    try {
      final producto = await ref
          .read(obtenerProductoPorCodigoProvider)
          .call(codigo);
      if (!mounted) return;

      if (producto != null) {
        ref
            .read(posCartProvider.notifier)
            .addLine(
              CartLine(
                productoId: producto.id!,
                codigoBarras: producto.codigoBarras,
                nombre: producto.nombre,
                precioUnitario: producto.precioVenta,
                cantidad: 1,
                stockDisponible: producto.stockActual,
                unidadMedida: producto.unidadMedida,
                permiteDecimales: producto.permiteDecimales,
                costoUnitario: producto.precioCosto,
              ),
            );
        _busquedaCtrl.clear();
        _busquedaQueryN.value = '';
        await ref.read(soundFeedbackProvider).success();
        _snack('Agregado: ${producto.nombre}');
      } else {
        _busquedaQueryN.value = codigo;
        _busquedaCtrl.text = codigo;
        await ref.read(soundFeedbackProvider).alert();
        _snack('Sin coincidencia exacta para $codigo; mostrando parecidos');
      }
    } on AppException catch (e) {
      if (mounted) _mostrarError(e.message);
    } catch (e) {
      if (mounted) _mostrarError('Error buscando por código: $e');
    }
  }

  // ===========================================================================
  // Fase 6.4 — lector de código de barras HID global
  // ===========================================================================

  /// Captura teclas físicas a NIVEL DE PANTALLA (sin enfocar el
  /// buscador ni tocar botones): un escáner USB/Bluetooth escribe como
  /// teclado y termina en Enter/Tab. Guardas anti-interferencia:
  /// 1. sin modificadores (Ctrl/Meta/Alt = atajos del sistema),
  /// 2. solo con la pestaña POS visible (el shell mantiene vivas todas
  ///    las ramas y este listener es global mientras el estado exista),
  /// 3. sin diálogo/ruta encima (el Enter y las teclas son del diálogo),
  /// 4. nunca con el buscador enfocado (ese flujo ya agrega al carrito
  ///    por `onSubmitted` — no se duplica),
  /// 5. patrón rápido de lector vía [LectorHidScanner] (digitación
  ///    humana no dispara nada).
  void _teclaFisicaGlobal() {
    final kb = HardwareKeyboard.instance;
    if (kb.isControlPressed || kb.isMetaPressed || kb.isAltPressed) {
      _lectorHid.limpiar();
      _teclasPrevias = Set.of(kb.keysPressed);
      return;
    }
    final actuales = kb.keysPressed;
    final nuevas = actuales.difference(_teclasPrevias);
    _teclasPrevias = Set.of(actuales);
    if (nuevas.isEmpty || !mounted) return;

    // Solo con la pestaña POS visible.
    final scope = context
        .getElementForInheritedWidgetOfExactType<BranchTickerScope>()
        ?.widget;
    if (scope is BranchTickerScope && scope.currentIndex != 0) return;

    // Diálogo u otra ruta encima: no interferir.
    final ruta = ModalRoute.of(context);
    if (ruta != null && !ruta.isCurrent) return;

    // El dueño escribe en el buscador: ese flujo ya gestiona el escaneo.
    if (_busquedaFocus.hasFocus) return;

    const modificadores = {
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.shiftRight,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.controlRight,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.altRight,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.metaRight,
      LogicalKeyboardKey.capsLock,
    };
    final relevantes = nuevas.where((k) => !modificadores.contains(k)).toList();
    if (relevantes.isEmpty) return; // solo modificadores: secuencia viva

    final codigo = _lectorHid.procesarTecla(
      relevantes.first,
      shift: kb.isShiftPressed,
      ahoraMs: DateTime.now().millisecondsSinceEpoch,
    );
    if (codigo != null) _procesarEscaneoHid(codigo);
  }

  /// Escaneo HID completo: misma ruta que el buscador enfocado —
  /// búsqueda exacta en Drift, agrega al carrito (o incrementa la
  /// cantidad si ya está) y sonido de éxito/error.
  Future<void> _procesarEscaneoHid(String codigo) async {
    await _buscarExactoOCatalogo(codigo);
  }

  Widget _resultadosCatalogo() {
    final resultados = ref.watch(busquedaProductosProvider(_busquedaQuery));
    return resultados.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (e, _) => Text(
        'No se pudo buscar en el catálogo: $e',
        style: const TextStyle(color: AppTheme.accentDanger, fontSize: 13),
      ),
      data: (productos) {
        final filtrados = _chipSel == 'todos'
            ? productos
            : _chipSel == 'favoritos'
            ? productos.where((p) => p.esFavorito).toList()
            : productos
                  .where((p) => p.categoriaId.toString() == _chipSel)
                  .toList();
        if (filtrados.isEmpty) {
          return Text(
            _chipSel == 'todos'
                ? 'Sin resultados para la búsqueda.'
                : 'Sin productos aquí. Prueba otra categoría.',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          );
        }
        return Column(
          children: filtrados.take(8).map((p) {
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.inventory_2_outlined,
                color: p.stockBajo
                    ? AppTheme.accentDanger
                    : AppTheme.accentCyan,
              ),
              title: Text(
                p.nombre,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                '${p.codigoBarras} · ${CurrencyUtils.format(p.precioVenta)}${p.permiteDecimales ? ' / ${p.unidadMedida}' : ''} · Stock: ${_fmtCantidad(p.stockActual)}',
                style: TextStyle(
                  color: p.stockBajo ? AppTheme.accentDanger : Colors.white70,
                  fontSize: 12,
                ),
              ),
              trailing: const Icon(
                Icons.add_circle_outline,
                color: AppTheme.accentGreen,
              ),
              onTap: () {
                ref
                    .read(posCartProvider.notifier)
                    .addLine(
                      CartLine(
                        productoId: p.id!,
                        codigoBarras: p.codigoBarras,
                        nombre: p.nombre,
                        precioUnitario: p.precioVenta,
                        cantidad: 1,
                        stockDisponible: p.stockActual,
                        unidadMedida: p.unidadMedida,
                        permiteDecimales: p.permiteDecimales,
                        costoUnitario: p.precioCosto,
                      ),
                    );
              },
            );
          }).toList(),
        );
      },
    );
  }

  /// Fila de totales. La fila [destacado] (TOTAL) recibe el
  /// tratamiento de cartelera del Paso 14: tipografía grande con
  /// cifras tabulares ([AppTheme.money]), label con tracking abierto
  /// y más aire vertical — jerarquía clara de un vistazo en caja.
  Widget _filaTotal(String label, String valor, {bool destacado = false}) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: destacado ? 8 : 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: destacado ? AppTheme.accentGreen : Colors.white70,
              fontSize: destacado ? 20 : 14,
              fontWeight: destacado ? FontWeight.w800 : FontWeight.w500,
              letterSpacing: destacado ? 0.6 : null,
            ),
          ),
          Text(
            valor,
            style: TextStyle(
              color: destacado ? AppTheme.accentGreen : Colors.white,
              fontSize: destacado ? 30 : 14,
            ).merge(AppTheme.money),
          ),
        ],
      ),
    );
  }

  /// Chip de estado del cobro (Paso 14): stock negativo (rojo,
  /// informativo — no bloquea) o fiado (cian). Sin estado activo se
  /// oculta (limpieza visual del bloque de cobro).
  Widget _estadoCobroChip(PosState state) {
    final String texto;
    final Color borde;
    final Color color;
    final IconData icono;
    if (state.tieneStockNegativo) {
      texto = 'STOCK NEGATIVO — no bloquea la venta';
      borde = AppTheme.borderDanger;
      color = AppTheme.accentDanger;
      icono = Icons.warning_amber_rounded;
    } else if (state.metodoPago == 'fiado') {
      texto = 'FIADO — crédito a cliente';
      borde = AppTheme.borderCyan;
      color = AppTheme.accentCyan;
      icono = Icons.receipt_long_rounded;
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          border: Border.all(color: borde, width: 1.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icono, color: color, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texto,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Paso 16: componentes M3 del POS ---

  /// Alta manual en hoja modal (Paso 18): la pantalla principal ya
  /// no scrollea; los campos viven aquí, accesibles desde el FAB.
  void _mostrarAltaManual() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          left: 20,
          right: 20,
          top: 8,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Agregar manual',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppTheme.darkTextSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _productoIdCtrl,
                focusNode: _manualFocus,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'ID producto (según catálogo)',
                  prefixIcon: Icon(
                    Icons.badge_outlined,
                    color: AppTheme.accentCyan,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _codigoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Código de barras (opcional)',
                  prefixIcon: Icon(
                    Icons.qr_code_scanner_rounded,
                    color: AppTheme.accentCyan,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nombreCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nombre del producto',
                  prefixIcon: Icon(
                    Icons.inventory_2_outlined,
                    color: AppTheme.accentCyan,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _precioCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Precio S/'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _cantidadCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Cantidad'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _stockCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Stock disp. (opc.)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 54,
                child: FilledButton(
                  onPressed: _agregarProducto,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentGreen,
                    foregroundColor: AppTheme.onPrimaryDark,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  child: const Text('Agregar al carrito'),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  void _montoRapido(double valor) {
    _recibidoCtrl.text = valor == valor.roundToDouble()
        ? valor.toInt().toString()
        : '$valor';
    ref.read(posCartProvider.notifier).setMontoRecibidoEfectivo(valor);
    HapticFeedback.selectionClick();
  }

  void _exactoTap() {
    _recibidoCtrl.clear();
    ref.read(posCartProvider.notifier).setMontoRecibidoEfectivo(0);
    HapticFeedback.selectionClick();
  }

  Widget _chipTermino(String termino) {
    return ActionChip(
      label: Text(termino),
      backgroundColor: AppTheme.surfaceContainerHigh,
      labelStyle: const TextStyle(
        color: AppTheme.darkText,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
      side: const BorderSide(color: Color(0x33FFFFFF)),
      onPressed: () {
        _busquedaCtrl.text = termino;
        _busquedaQueryN.value = termino;
        HapticFeedback.selectionClick();
      },
    );
  }

  Widget _chipsTerminos() {
    // Wrap (sin scroll horizontal): los chips jamás quedan cortados
    // en el borde ni saltan de posición entre frames.
    return Wrap(
      spacing: 8,
      children: [
        _chipTermino('Pan'),
        _chipTermino('Gaseosa'),
        _chipTermino('Agua'),
      ],
    );
  }

  /// Barra de cobro fija (Paso 17): total + CTA siempre visibles,
  /// patrón retail de mostrador. El desglose queda en la tarjeta de
  /// totales del scroll.
  Widget _checkoutBar(PosState s) {
    final deshabilitado = s.lines.isEmpty || s.isSubmitting;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.surfaceContainer : AppTheme.dayInk,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: deshabilitado
              ? (isDark ? AppTheme.glassBorder : AppTheme.dayInk)
              : cs.primary,
          width: 1.8,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOTAL A COBRAR',
                  style: TextStyle(
                    color: isDark
                        ? AppTheme.darkTextSecondary
                        : const Color(0xFFB8AEA2),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  CurrencyUtils.format(s.total),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark ? cs.primary : const Color(0xFF46B985),
                    fontSize: 28,
                  ).merge(AppTheme.money),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: deshabilitado ? null : _cobrar,
            style: FilledButton.styleFrom(
              backgroundColor: cs.primary,
              foregroundColor: cs.onPrimary,
              minimumSize: const Size(126, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            // «Cobrar» exacto (find.text del smoke test); la flecha
            // vive como icono Material para no perder el diseño.
            child: s.isSubmitting
                ? const Text('Cobrando…')
                : const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Cobrar'),
                      SizedBox(width: 6),
                      Icon(Icons.arrow_forward_rounded, size: 16),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // --- Paso 18: POS de una sola pantalla (sin scroll de página) ---

  Widget _headerM3() {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Saludo contractuale del smoke test (fluxo_go_smoke_test):
                // «Hola, Mi Tiendita» + «¿Qué vendemos hoy?» como Texts
                // independientes. Estilo editorial conservado.
                Text(
                  'Hola, Mi Tiendita',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  '¿Qué vendemos hoy?',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Agregar producto rápido',
            onPressed: () => showQuickAddSheet(
              context,
              onManual: _mostrarAltaManual,
              onScan: _escanearCamara,
              onCatalog: () => context.push('/productos'),
            ),
            style: IconButton.styleFrom(
              backgroundColor: cs.secondary,
              foregroundColor: const Color(0xFFFFFDF8),
            ),
            icon: const Icon(Icons.add_rounded, size: 22),
          ),
          IconButton(
            tooltip: 'Ventas en espera',
            onPressed: _pausarOVerCarritos,
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(
                  Icons.pause_circle_outline_rounded,
                  color: AppTheme.accentCyan,
                  size: 23,
                ),
                if ((ref.watch(carritosPausadosProvider).valueOrNull?.length ??
                        0) >
                    0)
                  Positioned(
                    right: -6,
                    top: -6,
                    child: CircleAvatar(
                      radius: 8,
                      backgroundColor: AppTheme.accentDanger,
                      child: Text(
                        '${ref.watch(carritosPausadosProvider).valueOrNull!.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: isDark ? 'Cambiar a modo Día' : 'Cambiar a modo Noche',
            onPressed: () => FluxoThemeMode.setDark(!isDark),
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              color: cs.secondary,
              size: 22,
            ),
          ),
          IconButton(
            tooltip: 'Historial de ventas',
            onPressed: () => context.push('/historial'),
            icon: Icon(Icons.history_rounded, color: cs.onSurface, size: 23),
          ),
          IconButton(
            tooltip: 'Catálogo',
            onPressed: () => context.push('/productos'),
            icon: Icon(Icons.menu_book_rounded, color: cs.onSurface, size: 22),
          ),
        ],
      ),
    );
  }

  /// Barra horizontal de chips de categorías/favoritos (Fase 3.2):
  /// filtra los resultados del buscador sin perder el texto escrito.
  Widget _chipsCategorias() {
    final cs = Theme.of(context).colorScheme;
    final categorias = ref.watch(categoriasProvider).valueOrNull ?? const [];
    Widget chip(String valor, String etiqueta, {IconData? icono}) {
      final sel = _chipSel == valor;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icono != null) ...[
                Icon(icono, size: 15),
                const SizedBox(width: 4),
              ],
              Text(etiqueta),
            ],
          ),
          selected: sel,
          selectedColor: cs.primary,
          onSelected: (_) => setState(() => _chipSel = valor),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('todos', 'Todos'),
          chip('favoritos', 'Favoritos', icono: Icons.star_rounded),
          for (final c in categorias.where((c) => c.activo))
            if (c.id != null) chip('${c.id}', c.nombre),
        ],
      ),
    );
  }

  /// Pausar la venta actual (con nota) o abrir el panel de en espera
  /// (Fase 3.3). Sin ítems en el carrito, abre directo el panel.
  Future<void> _pausarOVerCarritos() async {
    final estado = ref.read(posCartProvider);
    if (estado.lines.isEmpty) {
      await _mostrarPanelPausados();
      return;
    }
    final notaCtrl = TextEditingController();
    final nota = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pausar venta'),
        content: TextField(
          controller: notaCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nota (opcional)',
            hintText: 'Ej. Mesa 2, cliente regresa…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, notaCtrl.text.trim()),
            child: const Text('Pausar'),
          ),
        ],
      ),
    );
    notaCtrl.dispose();
    if (nota == null || !mounted) return;
    await ref
        .read(carritoPausadoDatasourceProvider)
        .guardar(
          etiqueta: nota.isEmpty ? null : nota,
          items: [
            for (final l in estado.lines)
              CarritoPausadoItem(
                productoId: l.productoId,
                cantidad: l.cantidad,
              ),
          ],
        );
    ref.read(posCartProvider.notifier).clearCart();
    ref.invalidate(carritosPausadosProvider);
    if (mounted)
      _snack('Venta pausada. Toca el ícono de pausa para retomarla.');
  }

  /// Panel de ventas en espera: retomar o eliminar cada carrito.
  Future<void> _mostrarPanelPausados() async {
    var futuro = ref.read(carritoPausadoDatasourceProvider).listar();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Ventas en espera'),
          content: SizedBox(
            width: 340,
            child: FutureBuilder<List<CarritoPausado>>(
              future: futuro,
              builder: (ctx2, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final carritos = snap.data ?? const <CarritoPausado>[];
                if (carritos.isEmpty) {
                  return const Text(
                    'No hay ventas en espera. Pausa la venta actual con '
                    'el ícono de pausa del encabezado.',
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final c in carritos)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.pause_circle_outline_rounded,
                          color: AppTheme.accentCyan,
                        ),
                        title: Text(
                          c.etiqueta ?? 'Sin nota',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          '${c.numItems} ítem(s) · ${_fmtFechaCorta(c.fecha)}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () async {
                                Navigator.pop(ctx);
                                await _retomarCarrito(c);
                              },
                              child: const Text('Retomar'),
                            ),
                            IconButton(
                              tooltip: 'Eliminar',
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: AppTheme.accentDanger,
                              ),
                              onPressed: () async {
                                await ref
                                    .read(carritoPausadoDatasourceProvider)
                                    .eliminar(c.id);
                                ref.invalidate(carritosPausadosProvider);
                                setLocal(() {
                                  futuro = ref
                                      .read(carritoPausadoDatasourceProvider)
                                      .listar();
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtFechaCorta(DateTime f) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(f.day)}/${dos(f.month)} ${dos(f.hour)}:${dos(f.minute)}';
  }

  /// Retoma un carrito pausado: reemplaza el actual (con confirmación
  /// si hay ítems) y restaura productos/cantidades desde el catálogo.
  Future<void> _retomarCarrito(CarritoPausado carrito) async {
    final estado = ref.read(posCartProvider);
    if (estado.lines.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reemplazar venta actual'),
          content: const Text(
            'Hay una venta en curso. Si retomas la pausada, la actual '
            'se descartará. ¿Continuar?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reemplazar'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final notifier = ref.read(posCartProvider.notifier);
    notifier.clearCart();
    var restaurados = 0;
    for (final item in carrito.items) {
      final producto = await ref
          .read(productoDatasourceProvider)
          .obtenerPorId(item.productoId);
      if (!mounted) return;
      if (producto == null) continue;
      notifier.addLine(
        CartLine(
          productoId: producto.id!,
          codigoBarras: producto.codigoBarras,
          nombre: producto.nombre,
          precioUnitario: producto.precioVenta,
          cantidad: item.cantidad,
          stockDisponible: producto.stockActual,
          unidadMedida: producto.unidadMedida,
          permiteDecimales: producto.permiteDecimales,
          costoUnitario: producto.precioCosto,
        ),
      );
      restaurados++;
    }
    await ref.read(carritoPausadoDatasourceProvider).eliminar(carrito.id);
    ref.invalidate(carritosPausadosProvider);
    if (mounted) {
      _snack(
        restaurados == carrito.items.length
            ? 'Venta retomada.'
            : 'Venta retomada con $restaurados de ${carrito.items.length} ítems '
                  '(algunos ya no están en el catálogo).',
      );
    }
  }

  Widget _buscadorPill() {
    return TextField(
      controller: _busquedaCtrl,
      focusNode: _busquedaFocus,
      decoration: InputDecoration(
        filled: true,
        fillColor: AppTheme.surfaceContainerHigh,
        hintText: 'Buscar o escanear código',
        hintStyle: const TextStyle(color: AppTheme.darkTextSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: Color(0x33FFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: AppTheme.accentGreen, width: 1.5),
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: AppTheme.accentCyan,
        ),
        suffixIcon: IconButton(
          tooltip: 'Escanear con cámara',
          icon: const Icon(
            Icons.qr_code_scanner_rounded,
            color: AppTheme.accentCyan,
          ),
          onPressed: _escanearCamara,
        ),
      ),
      onChanged: (v) => _busquedaQueryN.value = v.trim(),
      onSubmitted: _buscarExactoOCatalogo,
    );
  }

  Widget _carritoVacio() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.shopping_basket_outlined,
            color: AppTheme.accentCyan,
            size: 48,
          ),
          SizedBox(height: 12),
          Text(
            'Carrito vacío',
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Busca un producto o escanea su código',
            style: TextStyle(color: AppTheme.darkTextSecondary, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _lineaCarrito(CartLine line, PosCartNotifier notifier) {
    // Dos filas (Paso 21): imposible desbordar a cualquier ancho.
    // Antes una sola Row con stepper+monto+borrar podía pintar
    // fuera de los límites, y lo pintado fuera NO recibe toques
    // (framework: el hit-test exige estar dentro del bounds).
    final colorStock = line.excedeStock
        ? AppTheme.accentDanger
        : Colors.white70;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainer,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: line.excedeStock
                ? AppTheme.borderDanger
                : const Color(0x1FFFFFFF),
            width: line.excedeStock ? 1.5 : 1,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: line.excedeStock
                      ? AppTheme.borderDanger
                      : AppTheme.accentGreen.withValues(alpha: 0.18),
                  child: Text(
                    line.nombre.isEmpty ? '?' : line.nombre[0].toUpperCase(),
                    style: TextStyle(
                      color: line.excedeStock
                          ? AppTheme.accentDanger
                          : AppTheme.accentGreen,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${CurrencyUtils.format(line.precioUnitario)} × ${_fmtCantidad(line.cantidad)}${line.permiteDecimales ? ' / ${line.unidadMedida}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colorStock, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  CurrencyUtils.format(line.subtotal),
                  maxLines: 1,
                  style: TextStyle(
                    color: line.excedeStock
                        ? AppTheme.accentDanger
                        : Colors.white,
                  ).merge(AppTheme.money),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    line.stockDisponible != null
                        ? 'Stock: ${_fmtCantidad(line.stockDisponible!)}'
                        : 'Sin stock registrado',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colorStock, fontSize: 12),
                  ),
                ),
                IconButton(
                  tooltip: 'Menos',
                  onPressed: () => notifier.setCantidad(
                    line.productoId,
                    line.cantidad - (line.permiteDecimales ? 0.25 : 1),
                  ),
                  icon: const Icon(
                    Icons.remove_circle_outline,
                    color: AppTheme.accentCyan,
                  ),
                ),
                GestureDetector(
                  onTap: () => _editarCantidadExacta(line, notifier),
                  child: Text(
                    _fmtCantidad(line.cantidad),
                    style: const TextStyle(color: Colors.white)
                        .merge(AppTheme.money),
                  ),
                ),
                IconButton(
                  tooltip: 'Más',
                  onPressed: () => notifier.setCantidad(
                    line.productoId,
                    line.cantidad + (line.permiteDecimales ? 0.25 : 1),
                  ),
                  icon: const Icon(
                    Icons.add_circle_outline,
                    color: AppTheme.accentGreen,
                  ),
                ),
                IconButton(
                  tooltip: 'Quitar',
                  onPressed: () => notifier.removeLine(line.productoId),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppTheme.accentDanger,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _resumenCompacto(
    PosState state,
    PosCartNotifier notifier,
    double vueltoEfectivo,
    double saldoFiado,
  ) {
    return Column(
      children: [
        _filaTotal('Subtotal', CurrencyUtils.format(state.subtotal)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Descuento',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
              SizedBox(
                width: 118,
                child: TextField(
                  controller: _descuentoCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textAlign: TextAlign.right,
                  decoration: InputDecoration(
                    hintText: 'S/ 0.00',
                    hintStyle: const TextStyle(
                      color: AppTheme.darkTextSecondary,
                    ),
                    filled: true,
                    fillColor: AppTheme.surfaceContainerHigh,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0x33FFFFFF)),
                    ),
                  ),
                  onChanged: (v) => notifier.setDescuento(_parseDouble(v) ?? 0),
                ),
              ),
            ],
          ),
        ),
        if (vueltoEfectivo > 0)
          _filaTotal('Vuelto', CurrencyUtils.format(vueltoEfectivo)),
        if (saldoFiado > 0.01)
          _filaTotal(
            'Saldo pendiente (fiado)',
            CurrencyUtils.format(saldoFiado),
          ),
      ],
    );
  }

  Widget _bloquePago(
    PosState state,
    PosCartNotifier notifier,
    bool isDigital,
    double vueltoEfectivo,
    double saldoFiado,
  ) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titulo('Método de pago'),
          SegmentedPago(
            metodo: state.metodoPago,
            onChanged: (v) => notifier.setMetodoPago(v),
            metodosActivos: [
              for (final m
                  in ref.watch(metodosActivosProvider).valueOrNull ?? const [])
                (m.codigo, m.nombre),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _verificarCaja,
              icon: const Icon(
                Icons.account_balance_wallet_outlined,
                color: AppTheme.accentCyan,
              ),
              label: const Text(
                'Verificar caja abierta',
                style: TextStyle(color: AppTheme.accentCyan),
              ),
            ),
          ),
          if (_estadoCajaTexto != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                _estadoCajaTexto!,
                style: const TextStyle(
                  color: AppTheme.accentCyan,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ).merge(AppTheme.money),
              ),
            ),
          if (state.metodoPago == 'efectivo') ...[
            TextField(
              controller: _recibidoCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Monto recibido (vacío = exacto)',
              ),
              onChanged: (v) =>
                  notifier.setMontoRecibidoEfectivo(_parseDouble(v) ?? 0),
            ),
            const SizedBox(height: 10),
            QuickAmountChips(onExacto: _exactoTap, onAmount: _montoRapido),
          ],
          if (isDigital)
            TextField(
              controller: _referenciaCtrl,
              decoration: const InputDecoration(
                labelText: 'Referencia / código de operación',
              ),
              onChanged: notifier.setReferencia,
            ),
          if (state.metodoPago == 'fiado') ...[
            _selectorCliente(),
            const SizedBox(height: 10),
            TextField(
              controller: _pagoInicialCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Pago inicial en efectivo (0 = fiado 100%)',
              ),
              onChanged: (v) =>
                  notifier.setPagoInicialFiado(_parseDouble(v) ?? 0),
            ),
          ],
          if (state.metodoPago == 'mixto') ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _mixtoEfectivoCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Efectivo S/'),
                    onChanged: (v) =>
                        notifier.setMixtoEfectivo(_parseDouble(v) ?? 0),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _mixtoDigitalCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Yape S/'),
                    onChanged: (v) =>
                        notifier.setMixtoDigital(_parseDouble(v) ?? 0),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _referenciaCtrl,
              decoration: const InputDecoration(
                labelText: 'Referencia Yape (mixto)',
              ),
              onChanged: notifier.setReferencia,
            ),
            const SizedBox(height: 10),
            _selectorCliente(),
          ],
          const SizedBox(height: 10),
          _estadoCobroChip(state),
          _resumenCompacto(state, notifier, vueltoEfectivo, saldoFiado),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(posCartProvider);
    final notifier = ref.read(posCartProvider.notifier);
    final isDigital =
        state.metodoPago == 'yape' ||
        state.metodoPago == 'plin' ||
        state.metodoPago == 'tarjeta' ||
        state.metodoPago == 'transferencia';
    final totalItems = state.lines.fold<double>(
      0,
      (acc, l) => acc + l.cantidad,
    );
    final vueltoEfectivo =
        state.metodoPago == 'efectivo' &&
            state.montoRecibidoEfectivo > state.total
        ? state.montoRecibidoEfectivo - state.total
        : 0.0;
    final saldoFiado = state.metodoPago == 'fiado'
        ? state.total - state.pagoInicialFiado
        : state.metodoPago == 'mixto'
        ? state.total - state.mixtoEfectivo - state.mixtoDigital
        : 0.0;

    // POS de una sola pantalla: la acción "+" ahora vive en el header
    // para que jamás tape la barra fija de "Cobrar →".
    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: Column(
              children: [
                _headerM3(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: _buscadorPill(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: _chipsCategorias(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: _chipsTerminos(),
                ),
                // Panel de resultados de ALTO FIJO (248) que solo
                // escucha al buscador: teclear ya no reconstruye la
                // pantalla ni cambia tamaños entre caracteres.
                ValueListenableBuilder<String>(
                  valueListenable: _busquedaQueryN,
                  builder: (context, consulta, _) {
                    if (consulta.isEmpty && _chipSel == 'todos') {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                      child: Container(
                        height: 248,
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0x33FFFFFF)),
                        ),
                        padding: const EdgeInsets.all(12),
                        child: SingleChildScrollView(
                          child: _resultadosCatalogo(),
                        ),
                      ),
                    );
                  },
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(0, 14, 0, 8),
                          child: Row(
                            children: [
                              Expanded(child: _titulo('Carrito')),
                              Text(
                                '${_fmtCantidad(totalItems)} ítems · Subtotal '
                                '${CurrencyUtils.format(state.subtotal)}',
                                style: const TextStyle(
                                  color: AppTheme.accentCyan,
                                  fontSize: 13,
                                ).merge(AppTheme.money),
                              ),
                            ],
                          ),
                        ),
                        if (state.lines.isEmpty)
                          _carritoVacio()
                        else
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            padding: EdgeInsets.zero,
                            itemCount: state.lines.length,
                            itemBuilder: (context, index) =>
                                _lineaCarrito(state.lines[index], notifier),
                          ),
                        _bloquePago(
                          state,
                          notifier,
                          isDigital,
                          vueltoEfectivo,
                          saldoFiado,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _checkoutBar(state),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
