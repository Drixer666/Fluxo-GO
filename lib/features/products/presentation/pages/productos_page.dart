import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/products/domain/entities/producto.dart';
import 'package:fluxo_go/features/products/presentation/providers/producto_providers.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';

/// Gestión completa del catálogo: alta, búsqueda, edición y baja lógica.
///
/// Stock se ajusta desde Inventario (movimientos); aquí se mantienen
/// los datos comerciales del producto. Baja = `activo = false`.
class ProductosPage extends ConsumerStatefulWidget {
  const ProductosPage({super.key});

  @override
  ConsumerState<ProductosPage> createState() => _ProductosPageState();
}

class _ProductosPageState extends ConsumerState<ProductosPage> {
  final _busquedaCtrl = TextEditingController();
  String _busquedaQuery = '';
  bool _mostrarInactivos = false;

  @override
  void dispose() {
    _busquedaCtrl.dispose();
    super.dispose();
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

  void _invalidarCatalogo() {
    ref.invalidate(catalogoProductosProvider);
    ref.invalidate(busquedaProductosProvider);
  }

  Future<void> _abrirFormulario({Producto? existente}) async {
    final guardado = await showDialog<Producto>(
      context: context,
      builder: (_) => _ProductoFormDialog(existente: existente),
    );
    if (guardado == null || !mounted) return;

    try {
      if (existente == null) {
        await ref.read(crearProductoProvider).call(guardado);
        _snack('Producto creado: ${guardado.nombre}');
      } else {
        await ref.read(actualizarProductoProvider).call(guardado);
        _snack('Producto actualizado: ${guardado.nombre}');
      }
      await ref.read(soundFeedbackProvider).success();
      _invalidarCatalogo();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error guardando el producto: $e');
    }
  }

  Future<void> _alternarActivo(Producto p) async {
    try {
      await ref.read(actualizarProductoProvider).call(
            p.copyWith(activo: !p.activo),
          );
      await ref.read(soundFeedbackProvider).success();
      _snack(p.activo ? 'Producto desactivado' : 'Producto reactivado');
      _invalidarCatalogo();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error actualizando el producto: $e');
    }
  }

  List<Producto> _filtrar(List<Producto> productos) {
    final q = _busquedaQuery.toLowerCase();
    return productos.where((p) {
      if (!_mostrarInactivos && !p.activo) return false;
      if (q.isEmpty) return true;
      return p.nombre.toLowerCase().contains(q) ||
          p.codigoBarras.toLowerCase().contains(q);
    }).toList();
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

  @override
  Widget build(BuildContext context) {
    final catalogo = ref.watch(catalogoProductosProvider);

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
                  colors: [Color(0x4D00FF9D), Color(0x0000FF9D)],
                ),
              ),
              child: SizedBox(width: 280, height: 280),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const GlassCard(
                        child: Padding(
                          padding: EdgeInsets.all(20),
                          child: Row(
                            children: [
                              Icon(
                                Icons.inventory_2_rounded,
                                color: AppTheme.accentGreen,
                                size: 36,
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Catálogo de productos',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      'Fluxo GO · Alta, edición y baja',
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
                      TextField(
                        controller: _busquedaCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Buscar por nombre o código',
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: AppTheme.accentCyan,
                          ),
                        ),
                        onChanged: (v) =>
                            setState(() => _busquedaQuery = v.trim()),
                      ),
                      Row(
                        children: [
                          Switch(
                            value: _mostrarInactivos,
                            activeColor: AppTheme.accentGreen,
                            onChanged: (v) =>
                                setState(() => _mostrarInactivos = v),
                          ),
                          const Text(
                            'Mostrar inactivos',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: catalogo.when(
                    loading: () => const Center(
                      child: CircularProgressIndicator(),
                    ),
                    error: (e, _) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No se pudo cargar el catálogo: $e',
                          style: const TextStyle(
                            color: AppTheme.accentDanger,
                          ),
                        ),
                      ),
                    ),
                    data: (productos) {
                      final visibles = _filtrar(productos);
                      if (visibles.isEmpty) {
                        return const Center(
                          child: Text(
                            'Sin productos. Crea el primero con el botón +.',
                            style: TextStyle(color: Colors.white70),
                          ),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 90),
                        itemCount: visibles.length,
                        itemBuilder: (context, index) {
                          final p = visibles[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: GlassCard(
                              color: p.activo ? null : const Color(0x1AFFFFFF),
                              child: ListTile(
                                leading: Icon(
                                  Icons.inventory_2_outlined,
                                  color: !p.activo
                                      ? Colors.white38
                                      : (p.stockBajo
                                          ? AppTheme.accentDanger
                                          : AppTheme.accentGreen),
                                ),
                                title: Text(
                                  p.nombre,
                                  style: TextStyle(
                                    color: p.activo
                                        ? Colors.white
                                        : Colors.white38,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  '${p.codigoBarras} · '
                                  '${CurrencyUtils.format(p.precioVenta)} · '
                                  'Stock ${p.stockActual} · '
                                  '${p.activo ? 'Activo' : 'Inactivo'}',
                                  style: TextStyle(
                                    color: p.activo
                                        ? Colors.white70
                                        : Colors.white38,
                                    fontSize: 12,
                                  ),
                                ),
                                trailing: PopupMenuButton<String>(
                                  icon: const Icon(
                                    Icons.more_vert,
                                    color: AppTheme.accentCyan,
                                  ),
                                  onSelected: (opcion) {
                                    if (opcion == 'editar') {
                                      _abrirFormulario(existente: p);
                                    } else if (opcion == 'activo') {
                                      _alternarActivo(p);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: 'editar',
                                      child: Text('Editar'),
                                    ),
                                    PopupMenuItem(
                                      value: 'activo',
                                      child: Text(
                                        p.activo ? 'Desactivar' : 'Reactivar',
                                      ),
                                    ),
                                  ],
                                ),
                                onTap: () => _abrirFormulario(existente: p),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 20,
            bottom: 24,
            child: FloatingActionButton.extended(
              onPressed: () => _abrirFormulario(),
              backgroundColor: AppTheme.accentGreen,
              foregroundColor: Colors.black,
              icon: const Icon(Icons.add),
              label: const Text(
                'Nuevo',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Formulario de alta/edición de producto.
class _ProductoFormDialog extends StatefulWidget {
  final Producto? existente;

  const _ProductoFormDialog({this.existente});

  @override
  State<_ProductoFormDialog> createState() => _ProductoFormDialogState();
}

class _ProductoFormDialogState extends State<_ProductoFormDialog> {
  late final TextEditingController _codigo;
  late final TextEditingController _nombre;
  late final TextEditingController _descripcion;
  late final TextEditingController _costo;
  late final TextEditingController _precio;
  late final TextEditingController _stock;
  late final TextEditingController _minimo;
  String _unidad = 'und';
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.existente;
    _codigo = TextEditingController(text: p?.codigoBarras ?? '');
    _nombre = TextEditingController(text: p?.nombre ?? '');
    _descripcion = TextEditingController(text: p?.descripcion ?? '');
    _costo = TextEditingController(text: p?.precioCosto.toString() ?? '0');
    _precio = TextEditingController(text: p?.precioVenta.toString() ?? '');
    _stock = TextEditingController(text: p?.stockActual.toString() ?? '0');
    _minimo = TextEditingController(text: p?.stockMinimo.toString() ?? '0');
    _unidad = p?.unidad ?? 'und';
  }

  @override
  void dispose() {
    _codigo.dispose();
    _nombre.dispose();
    _descripcion.dispose();
    _costo.dispose();
    _precio.dispose();
    _stock.dispose();
    _minimo.dispose();
    super.dispose();
  }

  double? _num(TextEditingController ctrl) =>
      double.tryParse(ctrl.text.trim().replaceAll(',', '.'));

  int? _int(TextEditingController ctrl) => int.tryParse(ctrl.text.trim());

  void _guardar() {
    final codigo = _codigo.text.trim();
    final nombre = _nombre.text.trim();
    final descripcion = _descripcion.text.trim();
    final costo = _num(_costo);
    final precio = _num(_precio);
    final stock = _int(_stock);
    final minimo = _int(_minimo);

    if (codigo.isEmpty || nombre.isEmpty) {
      setState(() => _error = 'Código y nombre son obligatorios');
      return;
    }
    if (costo == null || precio == null || stock == null || minimo == null) {
      setState(() => _error = 'Precios y stocks deben ser números válidos');
      return;
    }

    final existente = widget.existente;
    final resultado = Producto(
      id: existente?.id,
      codigoBarras: codigo,
      nombre: nombre,
      descripcion: descripcion.isEmpty ? null : descripcion,
      precioCosto: costo,
      precioVenta: precio,
      stockActual: stock,
      stockMinimo: minimo,
      categoriaId: existente?.categoriaId,
      unidad: _unidad,
      activo: existente?.activo ?? true,
      version: existente?.version ?? 1,
      createdAt: existente?.createdAt,
    );
    Navigator.of(context).pop(resultado);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existente == null ? 'Nuevo producto' : 'Editar producto'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _codigo,
                decoration: const InputDecoration(
                  labelText: 'Código de barras / SKU',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nombre,
                decoration: const InputDecoration(labelText: 'Nombre'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _descripcion,
                decoration: const InputDecoration(
                  labelText: 'Descripción (opc.)',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _costo,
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
                      controller: _precio,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Precio S/',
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
                      controller: _stock,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Stock actual',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _minimo,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Stock mínimo',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _unidad,
                decoration: const InputDecoration(labelText: 'Unidad'),
                items: const [
                  DropdownMenuItem(value: 'und', child: Text('Unidad')),
                  DropdownMenuItem(value: 'lt', child: Text('Litro')),
                  DropdownMenuItem(value: 'kg', child: Text('Kilo')),
                  DropdownMenuItem(value: 'gr', child: Text('Gramo')),
                  DropdownMenuItem(value: 'paq', child: Text('Paquete')),
                  DropdownMenuItem(value: 'cj', child: Text('Caja')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _unidad = v);
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: AppTheme.accentDanger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: _guardar,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
