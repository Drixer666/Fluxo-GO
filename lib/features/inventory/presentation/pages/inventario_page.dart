import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/inventory/domain/entities/movimiento_stock.dart';
import 'package:fluxo_go/features/inventory/presentation/providers/movimiento_providers.dart';
import 'package:fluxo_go/features/products/domain/entities/producto.dart';
import 'package:fluxo_go/features/products/presentation/providers/producto_providers.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';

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
  final _motivoCtrl = TextEditingController();
  final _usuarioCtrl = TextEditingController(text: '1');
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
    _usuarioCtrl.dispose();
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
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
    final stockInicial = _parseInt(_stockIniCtrl.text);
    final stockMinimo = _parseInt(_stockMinAltaCtrl.text);
    if (precioVenta == null || precioCosto == null ||
        stockInicial == null || stockMinimo == null) {
      await _mostrarError('Revisa precios y stocks del alta (números válidos)');
      return;
    }

    setState(() => _procesando = true);
    try {
      final creado = await ref.read(crearProductoProvider).call(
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
    final cantidad = _parseInt(_cantidadCtrl.text);
    final usuarioId = _parseInt(_usuarioCtrl.text);
    if (cantidad == null) {
      await _mostrarError('Ingresa una cantidad/nuevo stock válido');
      return;
    }
    if (usuarioId == null || usuarioId <= 0) {
      await _mostrarError('Ingresa un usuario válido (ID mayor a 0)');
      return;
    }

    setState(() => _procesando = true);
    try {
      final MovimientoStock movimiento;
      switch (_tipoMovimiento) {
        case 'salida':
          movimiento = await ref.read(registrarSalidaProvider).call(
                productoId: producto.id!,
                cantidad: cantidad,
                motivo: _motivoCtrl.text,
                usuarioId: usuarioId,
              );
        case 'ajuste':
          movimiento = await ref.read(registrarAjusteProvider).call(
                productoId: producto.id!,
                nuevoStock: cantidad,
                motivo: _motivoCtrl.text,
                usuarioId: usuarioId,
              );
        case 'devolucion':
          final refTexto = _referenciaCtrl.text.trim();
          movimiento = await ref.read(registrarDevolucionProvider).call(
                productoId: producto.id!,
                cantidad: cantidad,
                motivo: _motivoCtrl.text,
                usuarioId: usuarioId,
                referenciaId:
                    refTexto.isEmpty ? null : _parseInt(refTexto),
              );
        default:
          movimiento = await ref.read(registrarEntradaProvider).call(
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
        '${movimiento.stockNuevo} (Δ ${movimiento.cantidad})',
      );
      _cantidadCtrl.clear();
      _motivoCtrl.clear();
      _referenciaCtrl.clear();
      _invalidarCatalogoEHistorial(producto.id);

      final refrescado =
          await ref.read(productoRepositoryProvider).obtenerPorId(producto.id!);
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
                '${p.codigoBarras} · Stock: ${p.stockActual}',
                style: TextStyle(
                  color: p.stockBajo
                      ? AppTheme.accentDanger
                      : Colors.white70,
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
                '${m.tipo} · Δ ${m.cantidad}',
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
            right: -70,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [Color(0x4D00FF9D), Color(0x0000FF9D)],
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
                              'Stock actual: ${producto.stockActual}'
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
                              value: _tipoMovimiento,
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
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _motivoCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Motivo',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _usuarioCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Usuario ID',
                                    ),
                                  ),
                                ),
                              ],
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
                                onPressed:
                                    _procesando ? null : _registrarMovimiento,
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
                              child: Center(
                                child: CircularProgressIndicator(),
                              ),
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
                                      'Δ ${m.cantidad}',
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
