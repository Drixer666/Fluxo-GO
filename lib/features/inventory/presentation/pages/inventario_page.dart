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

  Widget _tarjetaReposicion() {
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

  Widget _tarjetaVencimientos() {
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
                              setState(() => _diasVencimiento = d),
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

  Widget _resultadosBusqueda() {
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
                '${p.codigoBarras} · Stock: ${CurrencyUtils.cantidad(p.stockActual)}',
                style: TextStyle(
                  color: p.stockBajo ? AppTheme.accentDanger : Colors.white70,
                  fontSize: 12,
                ),
              ),
              onTap: () => setState(() => _producto = p),
            );
          }).toList(),
        );
      },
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

  @override
  Widget build(BuildContext context) {
    final recientes = ref.watch(movimientosRecientesProvider);
    final producto = _producto;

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
                            Icons.inventory_rounded,
                            color: AppTheme.accentGreen,
                            size: 36,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Inventario — Movimientos',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Fluxo GO · Entradas, salidas y ajustes',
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
                  _tarjetaReposicion(),
                  const SizedBox(height: 16),
                  _tarjetaVencimientos(),
                  const SizedBox(height: 16),

                  // --- Alta de producto ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Alta de producto'),
                          TextField(
                            controller: _codigoCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Código de barras / SKU',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _nombreAltaCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nombre',
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _costoCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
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
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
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
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 48,
                            child: GlassButton(
                              onPressed: _procesando ? null : _crearProducto,
                              child: const Text(
                                'Registrar producto',
                                style: TextStyle(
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

                  // --- Buscar / seleccionar ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Buscar y seleccionar'),
                          TextField(
                            controller: _busquedaCtrl,
                            decoration: const InputDecoration(
                              labelText: 'SKU, código o nombre',
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                color: AppTheme.accentCyan,
                              ),
                            ),
                            onChanged: (v) =>
                                setState(() => _busquedaQuery = v.trim()),
                          ),
                          const SizedBox(height: 10),
                          if (_busquedaQuery.isEmpty)
                            const Text(
                              'Escribe para buscar en el catálogo local.',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            )
                          else
                            _resultadosBusqueda(),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // --- Producto seleccionado + movimiento ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Movimiento de stock'),
                          if (producto == null)
                            const Text(
                              'Selecciona un producto del catálogo o créalo arriba.',
                              style: TextStyle(color: Colors.white70),
                            )
                          else ...[
                            Text(
                              producto.nombre,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${producto.codigoBarras} · '
                              '${CurrencyUtils.format(producto.precioVenta)} · '
                              'Stock actual: ${CurrencyUtils.cantidad(producto.stockActual)}'
                              '${producto.stockBajo ? ' ⚠ bajo mínimo (${producto.stockMinimo})' : ''}',
                              style: TextStyle(
                                color: producto.stockBajo
                                    ? AppTheme.accentDanger
                                    : Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 12),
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
                                  setState(() => _tipoMovimiento = v);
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
                              decoration: const InputDecoration(
                                labelText: 'Motivo',
                              ),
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
                            SizedBox(
                              height: 50,
                              child: GlassButton(
                                onPressed: _procesando
                                    ? null
                                    : _registrarMovimiento,
                                child: const Text(
                                  'Registrar movimiento',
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

                  // --- Historial del producto ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Historial del producto'),
                          _historialDelSeleccionado(),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // --- Recientes globales ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Movimientos recientes'),
                          recientes.when(
                            loading: () => const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                            error: (e, _) => Text(
                              'No se pudieron cargar los movimientos: $e',
                              style: const TextStyle(
                                color: AppTheme.accentDanger,
                              ),
                            ),
                            data: (movimientos) {
                              if (movimientos.isEmpty) {
                                return const Text(
                                  'Aún no hay movimientos registrados.',
                                  style: TextStyle(color: Colors.white70),
                                );
                              }
                              return Column(
                                children: movimientos.take(20).map((m) {
                                  return ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                      Icons.swap_horiz_rounded,
                                      color: AppTheme.accentCyan,
                                    ),
                                    title: Text(
                                      'Producto #${m.productoId} · ${m.tipo} · '
                                      'Δ ${CurrencyUtils.cantidad(m.cantidad)}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${m.stockAnterior} → ${m.stockNuevo} · '
                                      '${m.motivo} · ${_fmtFecha(m.fecha)}',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              );
                            },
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
        ],
      ),
    );
  }
}
