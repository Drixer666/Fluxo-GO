import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:share_plus/share_plus.dart';

import 'package:fluxo_go/features/backup/data/services/datos_exchange_service.dart';
import 'package:fluxo_go/features/inventory/domain/entities/movimiento_stock.dart';
import 'package:fluxo_go/features/inventory/presentation/providers/movimiento_providers.dart';
import 'package:fluxo_go/features/products/domain/entities/producto.dart';
import 'package:fluxo_go/features/products/presentation/providers/producto_providers.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/features/users/presentation/providers/usuario_providers.dart';
import 'package:fluxo_go/features/users/presentation/widgets/pin_dialog.dart';
import 'package:fluxo_go/core/animation/app_background.dart';
import 'package:fluxo_go/core/widgets/nube_pill.dart';
import 'package:go_router/go_router.dart';

/// Pantalla de inventario: alta de producto, selección, movimientos
/// (entrada/salida/ajuste/devolución) e historial.
///
/// Conectada a los casos de uso de Productos e Inventario; cada
/// movimiento actualiza el stock en transacción (datasource Drift).
class InventarioPage extends ConsumerStatefulWidget {
  const InventarioPage({super.key});

  @override
  ConsumerState<InventarioPage> createState() => _InventarioPageState();
}

class _InventarioPageState extends ConsumerState<InventarioPage> {
  final _codigoCtrl = TextEditingController();
  final _nombreAltaCtrl = TextEditingController();
  final _costoCtrl = TextEditingController(text: '0');
  final _precioAltaCtrl = TextEditingController();
  final _stockIniCtrl = TextEditingController(text: '0');
  final _stockMinAltaCtrl = TextEditingController(text: '0');
  final _busquedaCtrl = TextEditingController();
  final _cantidadCtrl = TextEditingController();
  int _diasVencimiento = 7;
  final _motivoCtrl = TextEditingController();
  final _referenciaCtrl = TextEditingController();

  Producto? _producto;
  String _busquedaQuery = '';
  String _tipoMovimiento = 'entrada';
  bool _procesando = false;

  @override
  void dispose() {
    _codigoCtrl.dispose();
    _nombreAltaCtrl.dispose();
    _costoCtrl.dispose();
    _precioAltaCtrl.dispose();
    _stockIniCtrl.dispose();
    _stockMinAltaCtrl.dispose();
    _busquedaCtrl.dispose();
    _cantidadCtrl.dispose();
    _motivoCtrl.dispose();
    _referenciaCtrl.dispose();
    super.dispose();
  }

  double? _parseDouble(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  int? _parseInt(String text) => int.tryParse(text.trim());

  String _fmtFecha(DateTime fecha) {
    final hora = fecha.hour.toString().padLeft(2, '0');
    final minuto = fecha.minute.toString().padLeft(2, '0');
    return '${fecha.day}/${fecha.month} $hora:$minuto';
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _mostrarError(String message) async {
    _snack(message);
    await ref.read(soundFeedbackProvider).error();
  }

  void _invalidarCatalogoEHistorial(int? productoId) {
    ref.invalidate(catalogoProductosProvider);
    ref.invalidate(busquedaProductosProvider);
    ref.invalidate(movimientosRecientesProvider);
    if (productoId != null) {
      ref.invalidate(historialProductoProvider(productoId));
    }
  }

  Future<void> _crearProducto() async {
    final precioVenta = _parseDouble(_precioAltaCtrl.text);
    final precioCosto = _parseDouble(_costoCtrl.text);
    final stockInicial = _parseDouble(_stockIniCtrl.text);
    final stockMinimo = _parseDouble(_stockMinAltaCtrl.text);
    if (precioVenta == null ||
        precioCosto == null ||
        stockInicial == null ||
        stockMinimo == null) {
      await _mostrarError('Revisa precios y stocks del alta (números válidos)');
      return;
    }

    setState(() => _procesando = true);
    try {
      final creado = await ref
          .read(crearProductoProvider)
          .call(
            Producto(
              codigoBarras: _codigoCtrl.text,
              nombre: _nombreAltaCtrl.text,
              precioCosto: precioCosto,
              precioVenta: precioVenta,
              stockActual: stockInicial,
              stockMinimo: stockMinimo,
            ),
          );
      if (!mounted) return;
      setState(() => _producto = creado);
      await ref.read(soundFeedbackProvider).success();
      _snack('Producto creado: ${creado.nombre} (id ${creado.id})');
      _codigoCtrl.clear();
      _nombreAltaCtrl.clear();
      _precioAltaCtrl.clear();
      _invalidarCatalogoEHistorial(creado.id);
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error creando producto: $e');
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  Future<void> _registrarMovimiento() async {
    final producto = _producto;
    if (producto == null || producto.id == null) {
      await _mostrarError('Selecciona primero un producto del catálogo');
      return;
    }
    final cantidad = _parseDouble(_cantidadCtrl.text);
    if (cantidad == null) {
      await _mostrarError('Ingresa una cantidad/nuevo stock válido');
      return;
    }
    // Autorización: ajuste exige admin; el resto, identidad confirmada.
    final esAjuste = _tipoMovimiento == 'ajuste';
    final autorizada = await requerirAutorizacion(
      context,
      ref,
      motivo: esAjuste
          ? 'Ajuste de inventario — requiere administrador'
          : 'Registrar movimiento — identifica al responsable',
      soloAdmin: esAjuste,
    );
    if (!autorizada || !mounted) return;
    final usuarioId = ref.read(usuarioSesionProvider)?.usuario.id;
    if (usuarioId == null || usuarioId <= 0) {
      await _mostrarError('No se pudo identificar al usuario responsable');
      return;
    }

    setState(() => _procesando = true);
    try {
      final MovimientoStock movimiento;
      switch (_tipoMovimiento) {
        case 'salida':
          movimiento = await ref
              .read(registrarSalidaProvider)
              .call(
                productoId: producto.id!,
                cantidad: cantidad,
                motivo: _motivoCtrl.text,
                usuarioId: usuarioId,
              );
        case 'ajuste':
          movimiento = await ref
              .read(registrarAjusteProvider)
              .call(
                productoId: producto.id!,
                nuevoStock: cantidad,
                motivo: _motivoCtrl.text,
                usuarioId: usuarioId,
              );
        case 'devolucion':
          final refTexto = _referenciaCtrl.text.trim();
          movimiento = await ref
              .read(registrarDevolucionProvider)
              .call(
                productoId: producto.id!,
                cantidad: cantidad,
                motivo: _motivoCtrl.text,
                usuarioId: usuarioId,
                referenciaId: refTexto.isEmpty ? null : _parseInt(refTexto),
              );
        default:
          movimiento = await ref
              .read(registrarEntradaProvider)
              .call(
                productoId: producto.id!,
                cantidad: cantidad,
                motivo: _motivoCtrl.text,
                usuarioId: usuarioId,
              );
      }
      if (!mounted) return;

      final sound = ref.read(soundFeedbackProvider);
      if (movimiento.stockNuevo < 0) {
        await sound.alert();
      } else {
        await sound.success();
      }
      _snack(
        '${movimiento.tipo}: ${movimiento.stockAnterior} → '
        '${CurrencyUtils.cantidad(movimiento.stockNuevo)} (Δ ${CurrencyUtils.cantidad(movimiento.cantidad)})',
      );
      _cantidadCtrl.clear();
      _motivoCtrl.clear();
      _referenciaCtrl.clear();
      _invalidarCatalogoEHistorial(producto.id);

      final refrescado = await ref
          .read(productoRepositoryProvider)
          .obtenerPorId(producto.id!);
      if (mounted && refrescado != null) {
        setState(() => _producto = refrescado);
      }
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error registrando movimiento: $e');
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  // ===========================================================================
  // Fase 4.2/4.3: reposición y vencimientos
  // ===========================================================================

  Widget _tarjetaReposicion(
    WidgetRef ref,
    void Function(VoidCallback) setSheet,
  ) {
    final async = ref.watch(reposicionProvider);
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.shopping_cart_rounded,
                  color: AppTheme.accentCyan,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(child: _titulo('Qué falta reponer')),
                FilledButton.tonalIcon(
                  onPressed: async.hasValue && async.value!.isNotEmpty
                      ? _mostrarPedido
                      : null,
                  icon: const Icon(Icons.assignment_rounded, size: 16),
                  label: const Text('Generar pedido'),
                ),
              ],
            ),
            async.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text(
                'No se pudo calcular la reposición: $e',
                style: const TextStyle(color: AppTheme.accentDanger),
              ),
              data: (faltantes) {
                if (faltantes.isEmpty) {
                  return const Text(
                    'Todo en orden: ningún producto está bajo el mínimo.',
                    style: TextStyle(color: Colors.white70),
                  );
                }
                final proveedores =
                    ref.watch(proveedoresProvider).valueOrNull ?? const [];
                String nombreProv(int? id) {
                  for (final pr in proveedores) {
                    if (pr.id == id) return pr.nombre;
                  }
                  return 'Sin proveedor';
                }

                final grupos = <int?, List<Producto>>{};
                for (final prod in faltantes) {
                  grupos.putIfAbsent(prod.proveedorId, () => []).add(prod);
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final entry in grupos.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 4),
                        child: Text(
                          nombreProv(entry.key),
                          style: const TextStyle(
                            color: AppTheme.accentCyan,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      for (final prod in entry.value)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${prod.nombre} · Stock '
                                '${CurrencyUtils.cantidad(prod.stockActual)} '
                                '(mín. ${CurrencyUtils.cantidad(prod.stockMinimo)})',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Registrar ingreso',
                              icon: const Icon(
                                Icons.login_rounded,
                                color: AppTheme.accentGreen,
                              ),
                              onPressed: () => _registrarIngresoRapido(prod),
                            ),
                          ],
                        ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _registrarIngresoRapido(Producto producto) async {
    final sugerida = (producto.stockMinimo - producto.stockActual);
    final cantidadCtrl = TextEditingController(
      text: CurrencyUtils.cantidad(sugerida > 0 ? sugerida : 1),
    );
    final costoCtrl = TextEditingController(
      text: producto.precioCosto.toStringAsFixed(2),
    );
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ingreso — ${producto.nombre}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: cantidadCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Cantidad que ingresa (${producto.unidadMedida})',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: costoCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Costo de compra (S/ por unidad)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Registrar ingreso'),
          ),
        ],
      ),
    );
    final cantidad = double.tryParse(
      cantidadCtrl.text.trim().replaceAll(',', '.'),
    );
    final costo = double.tryParse(costoCtrl.text.trim().replaceAll(',', '.'));
    cantidadCtrl.dispose();
    costoCtrl.dispose();
    if (confirmado != true || !mounted) return;
    if (cantidad == null || cantidad <= 0) {
      await _mostrarError('Ingresa una cantidad válida mayor a 0.');
      return;
    }
    final autorizada = await requerirAutorizacion(
      context,
      ref,
      motivo: 'Registrar ingreso — identifica al responsable',
    );
    if (!autorizada || !mounted) return;
    final usuarioId = ref.read(usuarioSesionProvider)?.usuario.id;
    if (usuarioId == null || usuarioId <= 0) {
      await _mostrarError('No se pudo identificar al usuario responsable');
      return;
    }
    try {
      await ref
          .read(registrarEntradaProvider)
          .call(
            productoId: producto.id!,
            cantidad: cantidad,
            motivo: 'Ingreso por reposición',
            usuarioId: usuarioId,
          );
      if (costo != null && costo >= 0 && costo != producto.precioCosto) {
        await ref
            .read(productoDatasourceProvider)
            .actualizar(producto.copyWith(precioCosto: costo));
      }
      ref.invalidate(reposicionProvider);
      ref.invalidate(catalogoProductosProvider);
      ref.invalidate(movimientosRecientesProvider);
      if (!mounted) return;
      _snack('Ingreso registrado: ${producto.nombre}');
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    }
  }

  /// Lista de pedido agrupada por proveedor, con cantidades editables;
  /// se comparte como texto plano o CSV.
  Future<void> _mostrarPedido() async {
    final faltantes = ref.read(reposicionProvider).valueOrNull ?? const [];
    if (faltantes.isEmpty) return;
    final proveedores = ref.read(proveedoresProvider).valueOrNull ?? const [];
    String nombreProv(int? id) {
      for (final pr in proveedores) {
        if (pr.id == id) return pr.nombre;
      }
      return 'Sin proveedor';
    }

    final ctrls = <int, TextEditingController>{
      for (final prod in faltantes)
        prod.id!: TextEditingController(
          text: CurrencyUtils.cantidad(
            (prod.stockMinimo - prod.stockActual) > 0
                ? (prod.stockMinimo - prod.stockActual)
                : 1,
          ),
        ),
    };
    void disposeCtrls() {
      for (final c in ctrls.values) c.dispose();
    }

    final grupos = <int?, List<Producto>>{};
    for (final prod in faltantes) {
      grupos.putIfAbsent(prod.proveedorId, () => []).add(prod);
    }

    final accion = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lista de pedido'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in grupos.entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 4),
                    child: Text(
                      nombreProv(entry.key),
                      style: const TextStyle(
                        color: AppTheme.accentCyan,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  for (final prod in entry.value)
                    Row(
                      children: [
                        Expanded(child: Text(prod.nombre)),
                        SizedBox(
                          width: 90,
                          child: TextField(
                            controller: ctrls[prod.id],
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: prod.unidadMedida,
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'csv'),
            child: const Text('Compartir CSV'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'texto'),
            child: const Text('Compartir texto'),
          ),
        ],
      ),
    );
    double cantidadDe(Producto p) =>
        double.tryParse(
          (ctrls[p.id]?.text ?? '').trim().replaceAll(',', '.'),
        ) ??
        0;

    if (accion == 'texto') {
      final sb = StringBuffer('LISTA DE PEDIDO — FluxoGO\n');
      for (final entry in grupos.entries) {
        sb.writeln('\n${nombreProv(entry.key)}:');
        for (final prod in entry.value) {
          sb.writeln(
            '- ${prod.nombre}: ${CurrencyUtils.cantidad(cantidadDe(prod))} '
            '${prod.unidadMedida} (stock ${CurrencyUtils.cantidad(prod.stockActual)})',
          );
        }
      }
      await Share.share(sb.toString(), subject: 'Lista de pedido FluxoGO');
    } else if (accion == 'csv') {
      final filas = <List<Object?>>[
        [
          'proveedor',
          'producto',
          'cantidad_sugerida',
          'unidad',
          'stock_actual',
          'stock_minimo',
        ],
        for (final entry in grupos.entries)
          for (final prod in entry.value)
            [
              nombreProv(entry.key),
              prod.nombre,
              CurrencyUtils.cantidad(cantidadDe(prod)),
              prod.unidadMedida,
              CurrencyUtils.cantidad(prod.stockActual),
              CurrencyUtils.cantidad(prod.stockMinimo),
            ],
      ];
      try {
        await DatosExchangeService(ref.read(appDatabaseProvider))
            .exportarYCompartir(
              nombreBase: 'pedido_reposicion',
              filas: filas,
              esXlsx: false,
            );
      } catch (e) {
        if (mounted) await _mostrarError('No se pudo compartir el CSV: $e');
      }
    }
    disposeCtrls();
  }

  Widget _tarjetaVencimientos(
    WidgetRef ref,
    void Function(VoidCallback) setSheet,
  ) {
    final async = ref.watch(catalogoProductosProvider);
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.event_busy_rounded,
                  color: AppTheme.accentWarning,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(child: _titulo('Vencimientos')),
              ],
            ),
            // Fila desplazable + texto compacto (fix 01-ene-2027:
            // "Próximos 30 días" se cortaba en pantallas angostas).
            SizedBox(
              height: 38,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final d in const [7, 15, 30])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text('$d días'),
                          selected: _diasVencimiento == d,
                          onSelected: (_) =>
                              setSheet(() => _diasVencimiento = d),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            async.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text(
                'No se pudieron cargar los vencimientos: $e',
                style: const TextStyle(color: AppTheme.accentDanger),
              ),
              data: (productos) {
                final hoy = DateTime.now();
                final limite = DateTime(
                  hoy.year,
                  hoy.month,
                  hoy.day,
                ).add(Duration(days: _diasVencimiento));
                final lista =
                    productos
                        .where(
                          (p) =>
                              p.controlaVencimiento &&
                              p.fechaVencimiento != null &&
                              !p.fechaVencimiento!.isAfter(limite),
                        )
                        .toList()
                      ..sort(
                        (a, b) =>
                            a.fechaVencimiento!.compareTo(b.fechaVencimiento!),
                      );
                if (lista.isEmpty) {
                  return const Text(
                    'Nada vence en este período.',
                    style: TextStyle(color: Colors.white70),
                  );
                }
                String fmt(DateTime f) =>
                    '${f.day.toString().padLeft(2, '0')}/'
                    '${f.month.toString().padLeft(2, '0')}/${f.year}';
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final p in lista)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.nombre,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            Text(
                              'Vence ${fmt(p.fechaVencimiento!)}',
                              style: TextStyle(
                                color:
                                    p.fechaVencimiento!.isBefore(
                                      DateTime(hoy.year, hoy.month, hoy.day),
                                    )
                                    ? AppTheme.accentDanger
                                    : AppTheme.accentWarning,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _historialDelSeleccionado() {
    final producto = _producto;
    if (producto == null || producto.id == null) {
      return const Text(
        'Selecciona un producto para ver su historial.',
        style: TextStyle(color: Colors.white70),
      );
    }
    final historial = ref.watch(historialProductoProvider(producto.id!));
    return historial.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        'No se pudo cargar el historial: $e',
        style: const TextStyle(color: AppTheme.accentDanger),
      ),
      data: (movimientos) {
        if (movimientos.isEmpty) {
          return const Text(
            'Este producto aún no tiene movimientos.',
            style: TextStyle(color: Colors.white70),
          );
        }
        return Column(
          children: movimientos.take(20).map((m) {
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                m.tipo == 'entrada' || m.tipo == 'devolucion'
                    ? Icons.arrow_circle_up_outlined
                    : Icons.arrow_circle_down_outlined,
                color: m.tipo == 'entrada' || m.tipo == 'devolucion'
                    ? AppTheme.accentGreen
                    : AppTheme.accentCyan,
              ),
              title: Text(
                '${m.tipo} · Δ ${CurrencyUtils.cantidad(m.cantidad)}',
                style: const TextStyle(color: Colors.white),
              ),
              subtitle: Text(
                '${m.stockAnterior} → ${m.stockNuevo} · ${m.motivo} · '
                '${_fmtFecha(m.fecha)}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            );
          }).toList(),
        );
      },
    );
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
  // Rediseño 2027 §4 — Inventario (lista primero + FAB)
  // ===========================================================================

  String _filtroInventario = 'todos';

  BoxDecoration _decoTarjeta({double radio = 16, Color? fondo, Color? borde}) =>
      BoxDecoration(
        color: fondo ?? AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(radio),
        border: Border.all(color: borde ?? AppTheme.borderSubtle),
      );

  /// Header limpio: título + subtítulo con conteo + pill Nube + botón
  /// sutil a Categorías/CSV-Excel (catálogo en /productos).
  Widget _headerInventario(int productosActivos) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Inventario', style: AppTheme.tituloPantalla),
              const SizedBox(height: 3),
              Text(
                '$productosActivos '
                '${productosActivos == 1 ? 'producto activo' : 'productos activos'}',
                style: AppTheme.subtituloPantalla,
              ),
            ],
          ),
        ),
        const NubePill(),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Categorías y CSV/Excel',
          child: SizedBox(
            width: 38,
            height: 38,
            child: OutlinedButton(
              onPressed: () => context.push('/productos'),
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppTheme.borderSubtle),
                ),
                foregroundColor: AppTheme.textSecondary,
              ),
              child: const Icon(Icons.tune_rounded, size: 18),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buscadorInventario() {
    return SizedBox(
      height: 50,
      child: TextField(
        controller: _busquedaCtrl,
        style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: AppTheme.surfaceInput,
          hintText: 'Buscar por nombre o código',
          hintStyle: const TextStyle(color: AppTheme.textSecondary),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppTheme.borderSubtle),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppTheme.borderSubtle),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppTheme.mint, width: 1.5),
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppTheme.coral,
            size: 20,
          ),
        ),
        onChanged: (v) => setState(() => _busquedaQuery = v.trim()),
      ),
    );
  }

  /// Dos tarjetas de alerta compactas lado a lado (spec §4.3): cada
  /// una abre en bottom sheet su vista detallada existente (reposición
  /// con lista de pedido; vencimientos con selector 7/15/30).
  Widget _filaAlertas() {
    final catalogo =
        ref.watch(catalogoProductosProvider).valueOrNull ?? const <Producto>[];
    final hoy = DateTime.now();
    final baseHoy = DateTime(hoy.year, hoy.month, hoy.day);
    final limite7 = baseHoy.add(const Duration(days: 7));
    final porReponer = catalogo.where((p) => p.stockBajo).length;
    final porVencer = catalogo
        .where(
          (p) =>
              p.controlaVencimiento &&
              p.fechaVencimiento != null &&
              !p.fechaVencimiento!.isAfter(limite7),
        )
        .length;

    return Row(
      children: [
        Expanded(
          child: _tarjetaAlerta(
            titulo: 'Por reponer',
            cantidad: porReponer,
            subtitulo: 'Stock bajo',
            fondo: AppTheme.coralBgSoft,
            borde: AppTheme.coralBorderSoft,
            color: AppTheme.coral,
            onTap: () => _mostrarSheetDetalle(_tarjetaReposicion),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _tarjetaAlerta(
            titulo: 'Por vencer',
            cantidad: porVencer,
            subtitulo: 'Próximos 7 días',
            fondo: const Color(0xFF282118),
            borde: const Color(0xFF6E5531),
            color: const Color(0xFFF2B45B),
            onTap: () => _mostrarSheetDetalle(_tarjetaVencimientos),
          ),
        ),
      ],
    );
  }

  Widget _tarjetaAlerta({
    required String titulo,
    required int cantidad,
    required String subtitulo,
    required Color fondo,
    required Color borde,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borde),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$cantidad',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitulo,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _mostrarSheetDetalle(
    Widget Function(WidgetRef, void Function(VoidCallback)) construir,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.85,
            ),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Consumer(
                  builder: (ctx2, ref2, _) => StatefulBuilder(
                    builder: (ctx3, setSheet) => construir(ref2, setSheet),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chipsFiltro() {
    Widget chip(String valor, String etiqueta) {
      final sel = _filtroInventario == valor;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(etiqueta),
          selected: sel,
          selectedColor: AppTheme.mint,
          backgroundColor: AppTheme.surfaceInput,
          side: BorderSide(
            color: sel ? Colors.transparent : AppTheme.borderSubtle,
          ),
          labelStyle: TextStyle(
            color: sel ? AppTheme.textOnAccent : AppTheme.textPrimary,
            fontSize: 13,
            fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          onSelected: (_) => setState(() => _filtroInventario = valor),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('todos', 'Todos'),
          chip('stock_bajo', 'Stock bajo'),
          chip('vencimientos', 'Vencimientos'),
          chip('favoritos', 'Favoritos'),
        ],
      ),
    );
  }

  /// Lista primero (spec §4.5): tarjetas de producto con miniatura,
  /// datos y badge de estado (vencimiento > stock bajo > normal).
  Widget _listaProductos() {
    final catalogoAsync = ref.watch(catalogoProductosProvider);
    final categorias = ref.watch(categoriasProvider).valueOrNull ?? const [];
    String nombreCategoria(int? id) {
      if (id == null) return 'Sin categoría';
      for (final c in categorias) {
        if (c.id == id) return c.nombre;
      }
      return 'Sin categoría';
    }

    return catalogoAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
      ),
      error: (e, _) => Text(
        'No se pudo cargar el catálogo: $e',
        style: const TextStyle(color: AppTheme.dangerText),
      ),
      data: (todos) {
        final q = _busquedaQuery.toLowerCase();
        final hoy = DateTime.now();
        final baseHoy = DateTime(hoy.year, hoy.month, hoy.day);
        final limite7 = baseHoy.add(const Duration(days: 7));
        final limiteVence = baseHoy.add(const Duration(days: 3));
        final lista = todos.where((p) {
          if (q.isNotEmpty &&
              !p.nombre.toLowerCase().contains(q) &&
              !p.codigoBarras.toLowerCase().contains(q)) {
            return false;
          }
          switch (_filtroInventario) {
            case 'stock_bajo':
              return p.stockBajo;
            case 'vencimientos':
              return p.controlaVencimiento &&
                  p.fechaVencimiento != null &&
                  !p.fechaVencimiento!.isAfter(limite7);
            case 'favoritos':
              return p.esFavorito;
            default:
              return true;
          }
        }).toList()..sort((a, b) => a.nombre.compareTo(b.nombre));

        if (lista.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: _decoTarjeta(),
            child: const Text(
              'Sin productos que coincidan. Crea uno con «Nuevo producto».',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          );
        }
        return Column(
          children: [
            for (final p in lista)
              _tarjetaProducto(
                p,
                nombreCategoria(p.categoriaId),
                baseHoy,
                limiteVence,
              ),
          ],
        );
      },
    );
  }

  Widget _tarjetaProducto(
    Producto p,
    String categoria,
    DateTime baseHoy,
    DateTime limiteVence,
  ) {
    final (textoBadge, fondoBadge, colorBadge) = _badgeProducto(
      p,
      baseHoy,
      limiteVence,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => _abrirGestionProducto(p),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: _decoTarjeta(),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppTheme.surfaceInput,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  p.nombre.isEmpty ? '?' : p.nombre[0].toUpperCase(),
                  style: const TextStyle(
                    color: AppTheme.coral,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$categoria · '
                      '${CurrencyUtils.format(p.precioVenta)}'
                      '${p.permiteDecimales ? '/${p.unidadMedida}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: fondoBadge,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  textoBadge,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: colorBadge,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  (String, Color, Color) _badgeProducto(
    Producto p,
    DateTime baseHoy,
    DateTime limiteVence,
  ) {
    if (p.controlaVencimiento && p.fechaVencimiento != null) {
      final f = p.fechaVencimiento!;
      if (!f.isAfter(baseHoy)) {
        return ('Vencido', AppTheme.dangerBgSoft, AppTheme.dangerText);
      }
      if (!f.isAfter(limiteVence)) {
        final dias = f.difference(baseHoy).inDays;
        return ('Vence $dias d', AppTheme.dangerBgSoft, AppTheme.dangerText);
      }
    }
    if (p.stockBajo) {
      return (
        '${CurrencyUtils.cantidad(p.stockActual)} ${p.unidadMedida}',
        AppTheme.coralBgSoft,
        AppTheme.coral,
      );
    }
    return (
      '${CurrencyUtils.cantidad(p.stockActual)} ${p.unidadMedida}',
      AppTheme.mintBgSoft,
      AppTheme.mint,
    );
  }

  /// Hoja de gestión del producto: movimiento de stock (misma lógica
  /// existente) + historial. El registro cierra la hoja y ejecuta el
  /// flujo original (errores como snack visibles en la página).
  Future<void> _abrirGestionProducto(Producto p) async {
    setState(() => _producto = p);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.88,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      p.nombre,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${p.codigoBarras} · '
                      'Stock: ${CurrencyUtils.cantidad(p.stockActual)}'
                      '${p.stockBajo ? ' · bajo mínimo (${CurrencyUtils.cantidad(p.stockMinimo)})' : ''}',
                      style: TextStyle(
                        color: p.stockBajo
                            ? AppTheme.dangerText
                            : AppTheme.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Movimiento de stock',
                      style: AppTheme.tituloTarjeta,
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: _tipoMovimiento,
                      decoration: const InputDecoration(
                        labelText: 'Tipo de movimiento',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'entrada',
                          child: Text('Entrada'),
                        ),
                        DropdownMenuItem(
                          value: 'salida',
                          child: Text('Salida'),
                        ),
                        DropdownMenuItem(
                          value: 'ajuste',
                          child: Text('Ajuste a stock absoluto'),
                        ),
                        DropdownMenuItem(
                          value: 'devolucion',
                          child: Text('Devolución'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setSheet(() => _tipoMovimiento = v);
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _cantidadCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: _tipoMovimiento == 'ajuste'
                            ? 'Nuevo stock absoluto'
                            : 'Cantidad',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _motivoCtrl,
                      decoration: const InputDecoration(labelText: 'Motivo'),
                    ),
                    if (_tipoMovimiento == 'devolucion') ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _referenciaCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Referencia venta (opc.)',
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: _procesando
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              _registrarMovimiento();
                            },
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
                      child: Text(
                        _procesando ? 'Registrando…' : 'Registrar movimiento',
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Historial del producto',
                      style: AppTheme.tituloTarjeta,
                    ),
                    const SizedBox(height: 8),
                    _historialDelSeleccionado(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Alta de producto en bottom sheet (FAB «Nuevo producto»): mismos
  /// campos y mismo caso de uso de siempre.
  Future<void> _mostrarSheetAlta() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Nuevo producto',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _codigoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Código de barras / SKU',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _nombreAltaCtrl,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _costoCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Costo S/',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _precioAltaCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Precio venta S/',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _stockIniCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Stock inicial',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _stockMinAltaCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Stock mínimo',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _procesando
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _crearProducto();
                        },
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
                  child: Text(
                    _procesando ? 'Registrando…' : 'Registrar producto',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalogo =
        ref.watch(catalogoProductosProvider).valueOrNull ?? const <Producto>[];
    final recientes = ref.watch(movimientosRecientesProvider);

    return Scaffold(
      // FAB pill «Nuevo producto» (spec §4.6).
      floatingActionButton: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: _mostrarSheetAlta,
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.mint,
            foregroundColor: AppTheme.textOnAccent,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
            elevation: 3,
          ),
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('Nuevo producto'),
        ),
      ),
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _headerInventario(catalogo.length),
                  const SizedBox(height: 12),
                  _buscadorInventario(),
                  const SizedBox(height: 12),
                  _filaAlertas(),
                  const SizedBox(height: 12),
                  _chipsFiltro(),
                  const SizedBox(height: 12),
                  _listaProductos(),
                  const SizedBox(height: 16),
                  _titulo('Movimientos recientes'),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: _decoTarjeta(),
                    child: recientes.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        ),
                      ),
                      error: (e, _) => Text(
                        'No se pudieron cargar los movimientos: $e',
                        style: const TextStyle(color: AppTheme.dangerText),
                      ),
                      data: (movimientos) {
                        if (movimientos.isEmpty) {
                          return const Text(
                            'Aún no hay movimientos registrados.',
                            style: TextStyle(color: AppTheme.textSecondary),
                          );
                        }
                        return Column(
                          children: movimientos
                              .take(20)
                              .map(
                                (m) => ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                    Icons.swap_horiz_rounded,
                                    color: AppTheme.coral,
                                  ),
                                  title: Text(
                                    'Producto #${m.productoId} · ${m.tipo} · '
                                    'Δ ${CurrencyUtils.cantidad(m.cantidad)}',
                                    style: const TextStyle(
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${m.stockAnterior} → ${m.stockNuevo} · '
                                    '${m.motivo} · ${_fmtFecha(m.fecha)}',
                                    style: const TextStyle(
                                      color: AppTheme.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        );
                      },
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
