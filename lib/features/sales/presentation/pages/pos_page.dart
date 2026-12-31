import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // HapticFeedback (no lo re-exporta material)
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/animation/dot_matrix.dart';
import 'package:fluxo_go/core/animation/motion_prefs.dart';
import 'package:fluxo_go/features/sales/presentation/widgets/m3_pos_widgets.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/barcode/presentation/providers/barcode_providers.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/turno_caja.dart';
import 'package:fluxo_go/features/customers/domain/entities/cliente.dart' as domain;
import 'package:fluxo_go/features/customers/presentation/providers/cliente_providers.dart';
import 'package:fluxo_go/features/cash_drawer/presentation/providers/caja_providers.dart';
import 'package:fluxo_go/features/products/presentation/providers/producto_providers.dart';
import 'package:fluxo_go/features/sales/domain/repositories/venta_repository.dart';
import 'package:fluxo_go/features/sales/domain/services/ticket_generator.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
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
  final _folioCtrl = TextEditingController();
  final _busquedaCtrl = TextEditingController();
  String _busquedaQuery = '';
  final _manualFocus = FocusNode();

  List<VentaResumen> _recientes = const [];
  bool _cargandoRecientes = false;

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
    _folioCtrl.dispose();
    _busquedaCtrl.dispose();
    _manualFocus.dispose();
    super.dispose();
  }

  double? _parseDouble(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  int? _parseInt(String text) => int.tryParse(text.trim());

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _mostrarError(String message) {
    _snack(message);
    ref.read(soundFeedbackProvider).error();
  }

  void _agregarProducto() {
    final productoId = _parseInt(_productoIdCtrl.text);
    final nombre = _nombreCtrl.text.trim();
    final precio = _parseDouble(_precioCtrl.text);
    final cantidad = _parseInt(_cantidadCtrl.text) ?? 1;
    final stockTexto = _stockCtrl.text.trim();
    final stock = stockTexto.isEmpty ? null : _parseInt(stockTexto);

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
      _mostrarError('El stock debe ser un número entero o dejarse vacío');
      return;
    }

    final codigo = _codigoCtrl.text.trim();
    ref.read(posCartProvider.notifier).addLine(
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
        _mostrarError(
          'No hay caja abierta. Abre un turno en la pantalla de Caja.',
        );
      } else {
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
      final cliente =
          await ref.read(autoguardarClienteProvider).call(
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
          onChanged: (v) =>
              setState(() => _busquedaClienteQuery = v.trim()),
        ),
        const SizedBox(height: 8),
        if (seleccionado != null)
          GlassCard(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  const Icon(
                    Icons.person_rounded,
                    color: AppTheme.accentGreen,
                  ),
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
                    icon: const Icon(
                      Icons.close,
                      color: AppTheme.accentDanger,
                    ),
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
    final resultados =
        ref.watch(busquedaClientesProvider(_busquedaClienteQuery));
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
      final ticket = TicketGenerator.generar(
        venta: venta,
        nombreCliente: _clienteSeleccionado?.nombre,
        nombreCajero: nombreCajero,
        nombreCaja: turno.nombre,
      );
      await _mostrarDialogoTicket(
        folio: folio,
        ticket: ticket,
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
    final reduce =
        (mq?.disableAnimations ?? false) || MotionPrefs.reduceMotion;
    if (reduce) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.scale(scale: 0.94 + 0.06 * t, child: child),
      ),
      child: child,
    );
  }

  Future<void> _mostrarDialogoTicket({
    required String folio,
    required String ticket,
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
      final usuario =
          await ref.read(obtenerUsuarioPorIdProvider).call(usuarioId);
      return usuario?.username ?? 'ID $usuarioId';
    } on Exception {
      return 'ID $usuarioId';
    }
  }

  /// Ticket de una venta ya registrada (toca un recent del historial).
  Future<void> _verTicketHistorial(String folio) async {
    try {
      final venta = await ref.read(obtenerVentaPorFolioProvider).call(folio);
      if (!mounted) return;
      if (venta == null) {
        _snack('No se encontró la venta $folio');
        return;
      }
      final nombreCajero = await _nombreUsuario(venta.usuarioId);
      if (!mounted) return;
      final ticket = TicketGenerator.generar(
        venta: venta,
        nombreCajero: nombreCajero,
      );
      await _mostrarDialogoTicket(folio: folio, ticket: ticket);
    } on AppException catch (e) {
      if (mounted) _mostrarError(e.message);
    } catch (e) {
      if (mounted) _mostrarError('Error cargando el ticket: $e');
    }
  }

  Future<void> _cargarRecientes() async {
    setState(() => _cargandoRecientes = true);
    try {
      final ventas = await ref.read(listarVentasProvider).call();
      if (mounted) {
        setState(() {
          _recientes = ventas;
          _cargandoRecientes = false;
        });
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() => _cargandoRecientes = false);
        _snack(e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargandoRecientes = false);
        _snack('No se pudieron cargar las ventas: $e');
      }
    }
  }

  Future<void> _buscarPorFolio() async {
    final folio = _folioCtrl.text.trim();
    if (folio.isEmpty) {
      _mostrarError('Ingresa un folio para buscar');
      return;
    }
    try {
      final venta = await ref.read(obtenerVentaPorFolioProvider).call(folio);
      if (!mounted) return;
      if (venta == null) {
        _mostrarError('No se encontró la venta con folio $folio');
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Venta ${venta.folio}'),
          content: Text(
            'Tipo: ${venta.tipo}\n'
            'Total: ${CurrencyUtils.format(venta.total)}\n'
            'Pagado: ${CurrencyUtils.format(venta.montoPagado)}\n'
            'Saldo: ${CurrencyUtils.format(venta.saldoPendiente)}\n'
            'Método: ${venta.metodoPago}\n'
            'Ítems: ${venta.items.length} · Pagos: ${venta.pagos.length}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } on AppException catch (e) {
      if (mounted) _mostrarError(e.message);
    } catch (e) {
      if (mounted) _mostrarError('Error al buscar la venta: $e');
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

  /// Resultados de búsqueda en catálogo. Solo se invoca (y por tanto solo
  /// se consulta la BD) cuando el texto de búsqueda no está vacío.
  /// Escanea con cámara y agrega el producto si el código es exacto.
  /// Cancelar el escaneo (null) no muestra error.
  Future<void> _escanearCamara() async {
    try {
      final codigo =
          await ref.read(barcodeScannerServiceProvider).escanearConCamara();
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
      final producto =
          await ref.read(obtenerProductoPorCodigoProvider).call(codigo);
      if (!mounted) return;

      if (producto != null) {
        ref.read(posCartProvider.notifier).addLine(
              CartLine(
                productoId: producto.id!,
                codigoBarras: producto.codigoBarras,
                nombre: producto.nombre,
                precioUnitario: producto.precioVenta,
                cantidad: 1,
                stockDisponible: producto.stockActual,
              ),
            );
        _busquedaCtrl.clear();
        setState(() => _busquedaQuery = '');
        await ref.read(soundFeedbackProvider).success();
        _snack('Agregado: ${producto.nombre}');
      } else {
        setState(() {
          _busquedaQuery = codigo;
          _busquedaCtrl.text = codigo;
        });
        await ref.read(soundFeedbackProvider).alert();
        _snack('Sin coincidencia exacta para $codigo; mostrando parecidos');
      }
    } on AppException catch (e) {
      if (mounted) _mostrarError(e.message);
    } catch (e) {
      if (mounted) _mostrarError('Error buscando por código: $e');
    }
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
        if (productos.isEmpty) {
          return const Text(
            'Sin resultados para la búsqueda.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          );
        }
        return Column(
          children: productos.take(8).map((p) {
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
                '${p.codigoBarras} · ${CurrencyUtils.format(p.precioVenta)} · Stock: ${p.stockActual}',
                style: TextStyle(
                  color: p.stockBajo
                      ? AppTheme.accentDanger
                      : Colors.white70,
                  fontSize: 12,
                ),
              ),
              trailing: const Icon(
                Icons.add_circle_outline,
                color: AppTheme.accentGreen,
              ),
              onTap: () {
                ref.read(posCartProvider.notifier).addLine(
                      CartLine(
                        productoId: p.id!,
                        codigoBarras: p.codigoBarras,
                        nombre: p.nombre,
                        precioUnitario: p.precioVenta,
                        cantidad: 1,
                        stockDisponible: p.stockActual,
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

  void _enfocarManual() {
    FocusScope.of(context).requestFocus(_manualFocus);
  }

  void _montoRapido(double valor) {
    _recibidoCtrl.text =
        valor == valor.roundToDouble() ? valor.toInt().toString() : '$valor';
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
        setState(() {
          _busquedaCtrl.text = termino;
          _busquedaQuery = termino;
        });
        HapticFeedback.selectionClick();
      },
    );
  }

  Widget _chipsTerminos() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _chipTermino('Pan'),
        _chipTermino('Gaseosa'),
        _chipTermino('Galletas'),
        _chipTermino('Agua'),
        _chipTermino('Arroz'),
        _chipTermino('Aceite'),
      ],
    );
  }

  /// Barra de cobro fija (Paso 17): total + CTA siempre visibles,
  /// patrón retail de mostrador. El desglose queda en la tarjeta de
  /// totales del scroll.
  Widget _checkoutBar(PosState s) {
    final deshabilitado = s.lines.isEmpty || s.isSubmitting;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppTheme.borderEmerald, width: 1.5),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TOTAL A COBRAR',
                  style: TextStyle(
                    color: AppTheme.accentCyan,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  CurrencyUtils.format(s.total),
                  style: const TextStyle(
                    color: AppTheme.accentGreen,
                    fontSize: 30,
                  ).merge(AppTheme.money),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: deshabilitado ? null : _cobrar,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.accentGreen,
              foregroundColor: AppTheme.onPrimaryDark,
              minimumSize: const Size(150, 56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              textStyle: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
            child: Text(s.isSubmitting ? 'Registrando…' : 'Cobrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(posCartProvider);
    final notifier = ref.read(posCartProvider.notifier);
    final isDigital = state.metodoPago == 'yape' ||
        state.metodoPago == 'plin' ||
        state.metodoPago == 'tarjeta' ||
        state.metodoPago == 'transferencia';
    final totalItems =
        state.lines.fold<int>(0, (acc, l) => acc + l.cantidad);
    final vueltoEfectivo = state.metodoPago == 'efectivo' &&
            state.montoRecibidoEfectivo > state.total
        ? state.montoRecibidoEfectivo - state.total
        : 0.0;
    final saldoFiado = state.metodoPago == 'fiado'
        ? state.total - state.pagoInicialFiado
        : state.metodoPago == 'mixto'
            ? state.total - state.mixtoEfectivo - state.mixtoDigital
            : 0.0;

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => showQuickAddSheet(
          context,
          onManual: _enfocarManual,
          onScan: _escanearCamara,
          onCatalog: () => context.push('/productos'),
        ),
        backgroundColor: AppTheme.accentGreen,
        foregroundColor: AppTheme.onPrimaryDark,
        child: const Icon(Icons.add),
      ),
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hola, Mi Tiendita',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '¿Qué vendemos hoy?',
                        style: TextStyle(
                          color: AppTheme.darkTextSecondary,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.accentCyan.withValues(alpha: 0.1),
                          border: Border.all(
                            color: AppTheme.borderCyan,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'OFFLINE-FIRST',
                          style: TextStyle(
                            color: AppTheme.accentCyan,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // --- Agregar producto ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Agregar producto'),
                          TextField(
                            controller: _busquedaCtrl,
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: AppTheme.surfaceContainerHigh,
                              hintText: 'Buscar o escanear código',
                              hintStyle: const TextStyle(
                                color: AppTheme.darkTextSecondary,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 16,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(999),
                                borderSide: BorderSide.none,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(999),
                                borderSide: const BorderSide(
                                  color: Color(0x33FFFFFF),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(999),
                                borderSide: const BorderSide(
                                  color: AppTheme.accentGreen,
                                  width: 1.5,
                                ),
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
                            onChanged: (v) =>
                                setState(() => _busquedaQuery = v.trim()),
                            onSubmitted: _buscarExactoOCatalogo,
                          ),
                          const SizedBox(height: 10),
                          _chipsTerminos(),
                          const SizedBox(height: 10),
                          if (_busquedaQuery.isEmpty)
                            const Text(
                              'Escribe para buscar en el catálogo local y '
                              'toca un resultado para agregarlo al carrito.',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            )
                          else
                            _resultadosCatalogo(),
                          const SizedBox(height: 14),
                          const Text(
                            'o agrégalo manualmente:',
                            style: TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 10),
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
                                  decoration: const InputDecoration(
                                    labelText: 'Precio S/',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _cantidadCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Cantidad',
                                  ),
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
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 50,
                            child: GlassButton(
                              onPressed: _agregarProducto,
                              child: const Text(
                                'Agregar al carrito',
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

                  // --- Alerta stock negativo (no bloqueante) ---
                  if (state.tieneStockNegativo) ...[
                    const GlassCard(
                      color: Color(0x33FFB340),
                      child: const Padding(
                        padding: EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: Color(0xFFFFB340),
                              size: 26,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Stock negativo permitido: una línea supera '
                                'el stock disponible. El cobro NO se bloquea; '
                                'regulariza el inventario después.',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // --- Carrito ---
Row(
                    children: [
                      Expanded(child: _titulo('Carrito')),
                      Text(
                        '$totalItems ítems · Subtotal '
                        '${CurrencyUtils.format(state.subtotal)}',
                        style: const TextStyle(
                          color: AppTheme.accentCyan,
                          fontSize: 13,
                        ).merge(AppTheme.money),
                      ),
                    ],
                  ),
                  if (state.lines.isEmpty)
                    const GlassCard(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Carrito vacío. Agrega el primer producto.',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    )
                  else
                    ...state.lines.map((line) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GlassCard(
                          color: line.excedeStock
                              ? const Color(0x33FF3B30)
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: line.excedeStock
                                      ? AppTheme.borderDanger
                                      : AppTheme.accentGreen
                                          .withValues(alpha: 0.18),
                                  child: Text(
                                    line.nombre.isEmpty
                                        ? '?'
                                        : line.nombre[0].toUpperCase(),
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        '${CurrencyUtils.format(line.precioUnitario)} × ${line.cantidad}'
                                        '${line.stockDisponible != null ? ' · Stock: ${line.stockDisponible}' : ''}',
                                        style: TextStyle(
                                          color: line.excedeStock
                                              ? AppTheme.accentDanger
                                              : Colors.white70,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // Stepper stock con targets de 48dp;
                                // la fila no desborda (Expanded+ellipsis).
                                IconButton(
                                  tooltip: 'Menos',
                                  onPressed: () => notifier.setCantidad(
                                    line.productoId,
                                    line.cantidad - 1,
                                  ),
                                  icon: const Icon(
                                    Icons.remove_circle_outline,
                                    color: AppTheme.accentCyan,
                                  ),
                                ),
                                Text(
                                  '${line.cantidad}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                  ).merge(AppTheme.money),
                                ),
                                IconButton(
                                  tooltip: 'Más',
                                  onPressed: () => notifier.setCantidad(
                                    line.productoId,
                                    line.cantidad + 1,
                                  ),
                                  icon: const Icon(
                                    Icons.add_circle_outline,
                                    color: AppTheme.accentGreen,
                                  ),
                                ),
                                Text(
                                  CurrencyUtils.format(line.subtotal),
                                  style: TextStyle(
                                    color: line.excedeStock
                                        ? AppTheme.accentDanger
                                        : Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      notifier.removeLine(line.productoId),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: AppTheme.accentDanger,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 16),

                  // --- Pago ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Método de pago'),
                          SegmentedPago(
                            metodo: state.metodoPago,
                            onChanged: (v) =>
                                notifier.setMetodoPago(v),
                          ),
                          const SizedBox(height: 8),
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
                          const SizedBox(height: 12),
                          if (state.metodoPago == 'efectivo')
                            TextField(
                              controller: _recibidoCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Monto recibido (vacío = exacto)',
                              ),
                              onChanged: (v) =>
                                  notifier.setMontoRecibidoEfectivo(
                                _parseDouble(v) ?? 0,
                              ),
                            ),
                          const SizedBox(height: 10),
                          QuickAmountChips(
                            onExacto: _exactoTap,
                            onAmount: _montoRapido,
                          ),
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
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText:
                                    'Pago inicial en efectivo (0 = fiado 100%)',
                              ),
                              onChanged: (v) => notifier.setPagoInicialFiado(
                                _parseDouble(v) ?? 0,
                              ),
                            ),
                          ],
                          if (state.metodoPago == 'mixto') ...[
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _mixtoEfectivoCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Efectivo S/',
                                    ),
                                    onChanged: (v) =>
                                        notifier.setMixtoEfectivo(
                                      _parseDouble(v) ?? 0,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _mixtoDigitalCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Yape S/',
                                    ),
                                    onChanged: (v) =>
                                        notifier.setMixtoDigital(
                                      _parseDouble(v) ?? 0,
                                    ),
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
                            const SizedBox(height: 12),
                            _selectorCliente(),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // --- Totales ---
                  // Borde de acento (Paso 14): esmeralda en estado
                  // normal, rojo cuando hay stock negativo en el
                  // carrito (informativo, no bloquea).
                  GlassCard(
                    borderColor: state.tieneStockNegativo
                        ? AppTheme.borderDanger
                        : AppTheme.borderEmerald,
                    borderWidth: 1.5,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Totales'),
                          const DotMatrixDivider(),
                          const SizedBox(height: 8),
                          _filaTotal(
                            'Subtotal',
                            CurrencyUtils.format(state.subtotal),
                          ),
                          TextField(
                            controller: _descuentoCtrl,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Descuento S/',
                            ),
                            onChanged: (v) => notifier.setDescuento(
                              _parseDouble(v) ?? 0,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _filaTotal(
                            'Impuesto (18%)',
                            CurrencyUtils.format(state.impuesto),
                          ),
                          if (vueltoEfectivo > 0)
                            _filaTotal(
                              'Vuelto',
                              CurrencyUtils.format(vueltoEfectivo),
                            ),
                          if (saldoFiado > 0.01)
                            _filaTotal(
                              'Saldo pendiente (fiado)',
                              CurrencyUtils.format(saldoFiado),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // --- Estado visual del cobro (Paso 14) ---
                  _estadoCobroChip(state),

                  const SizedBox(height: 8),

                  // --- Recientes / búsqueda por folio ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Ventas recientes'),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _folioCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Buscar por folio',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                onPressed: _buscarPorFolio,
                                icon: const Icon(
                                  Icons.search_rounded,
                                  color: AppTheme.accentCyan,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 44,
                            child: GlassButton(
                              onPressed:
                                  _cargandoRecientes ? null : _cargarRecientes,
                              color: AppTheme.accentCyan,
                              child: Text(
                                _cargandoRecientes
                                    ? 'Cargando...'
                                    : 'Cargar ventas recientes',
                                style: const TextStyle(
                                  color: Colors.black,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => context.push('/historial'),
                            icon: const Icon(
                              Icons.history_rounded,
                              color: AppTheme.accentCyan,
                              size: 18,
                            ),
                            label: const Text(
                              'Ver historial completo con filtros',
                              style: TextStyle(color: AppTheme.accentCyan),
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (_recientes.isEmpty)
                            const Text(
                              'Sin ventas cargadas todavía. Toca «Cargar» '
                              'para listar resumenes desde la base local.',
                              style: TextStyle(color: Colors.white70),
                            )
                          else
                            ..._recientes.map(
                              (r) => Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 5,
                                ),
                                child: GestureDetector(
                                  onTap: () => _verTicketHistorial(r.folio),
                                  behavior: HitTestBehavior.opaque,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${r.folio} · ${r.tipo} · ${r.metodoPago}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        CurrencyUtils.format(r.total),
                                        style: const TextStyle(
                                          color: AppTheme.accentGreen,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${r.fecha.day}/${r.fecha.month} ${r.fecha.hour}:${r.fecha.minute.toString().padLeft(2, '0')}',
                                        style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      const Icon(
                                        Icons.receipt_long_rounded,
                                        color: AppTheme.accentCyan,
                                        size: 16,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                    ],
                  ),
                ),
                ),
                _checkoutBar(state),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
