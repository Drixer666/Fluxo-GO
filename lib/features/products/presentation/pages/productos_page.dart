import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:file_picker/file_picker.dart';

import 'package:fluxo_go/features/backup/data/services/datos_exchange_service.dart';
import 'package:fluxo_go/features/inventory/domain/entities/proveedor.dart';
import 'package:fluxo_go/features/inventory/presentation/providers/movimiento_providers.dart';
import 'package:fluxo_go/features/products/domain/entities/categoria.dart';
import 'package:fluxo_go/features/products/domain/entities/producto.dart';
import 'package:fluxo_go/features/products/presentation/providers/producto_providers.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/core/animation/app_background.dart';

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
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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
      await ref
          .read(actualizarProductoProvider)
          .call(p.copyWith(activo: !p.activo));
      await ref.read(soundFeedbackProvider).success();
      _snack(p.activo ? 'Producto desactivado' : 'Producto reactivado');
      _invalidarCatalogo();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error actualizando el producto: $e');
    }
  }

  /// Gestión básica de categorías (Fase 3.2): crear, renombrar,
  /// activar/desactivar y reordenar (orden de los chips en el POS).
  Future<void> _mostrarCategorias() async {
    final ds = ref.read(productoDatasourceProvider);
    var futuro = ds.listarCategorias();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Categorías'),
          content: SizedBox(
            width: 340,
            child: FutureBuilder<List<Categoria>>(
              future: futuro,
              builder: (ctx2, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final cats = snap.data ?? const <Categoria>[];
                if (cats.isEmpty) {
                  return const Text(
                    'Sin categorías todavía. Crea la primera con el botón '
                    'de abajo.',
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < cats.length; i++)
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () async {
                                final renombre = await _preguntarTexto(
                                  ctx,
                                  'Renombrar categoría',
                                  cats[i].nombre,
                                );
                                if (renombre == null ||
                                    renombre.isEmpty ||
                                    cats[i].id == null) {
                                  return;
                                }
                                await ds.actualizarCategoria(
                                  cats[i].id!,
                                  nombre: renombre,
                                );
                                setLocal(() => futuro = ds.listarCategorias());
                              },
                              child: Text(
                                cats[i].nombre,
                                style: TextStyle(
                                  color: cats[i].activo
                                      ? Colors.white
                                      : Colors.white38,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Subir',
                            icon: const Icon(
                              Icons.arrow_upward_rounded,
                              size: 18,
                            ),
                            onPressed: (i == 0 || cats[i].id == null)
                                ? null
                                : () async {
                                    await ds.moverCategoria(cats[i].id!, -1);
                                    setLocal(
                                      () => futuro = ds.listarCategorias(),
                                    );
                                  },
                          ),
                          IconButton(
                            tooltip: 'Bajar',
                            icon: const Icon(
                              Icons.arrow_downward_rounded,
                              size: 18,
                            ),
                            onPressed:
                                (i == cats.length - 1 || cats[i].id == null)
                                ? null
                                : () async {
                                    await ds.moverCategoria(cats[i].id!, 1);
                                    setLocal(
                                      () => futuro = ds.listarCategorias(),
                                    );
                                  },
                          ),
                          Switch(
                            value: cats[i].activo,
                            onChanged: cats[i].id == null
                                ? null
                                : (v) async {
                                    await ds.actualizarCategoria(
                                      cats[i].id!,
                                      activo: v,
                                    );
                                    setLocal(
                                      () => futuro = ds.listarCategorias(),
                                    );
                                  },
                          ),
                        ],
                      ),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final nombre = await _preguntarTexto(
                  ctx,
                  'Nueva categoría',
                  '',
                );
                if (nombre == null || nombre.isEmpty) return;
                await ds.crearCategoria(nombre);
                setLocal(() => futuro = ds.listarCategorias());
              },
              child: const Text('Nueva categoría'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      ),
    );
    ref.invalidate(categoriasProvider);
  }

  Future<String?> _preguntarTexto(
    BuildContext context,
    String titulo,
    String inicial,
  ) async {
    final ctrl = TextEditingController(text: inicial);
    final valor = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return valor;
  }

  /// Importación masiva de productos desde CSV/XLSX (Fase 3.4):
  /// previsualiza (nuevos/actualizar/errores) y recién ahí aplica.
  Future<void> _importarProductos() async {
    final pick = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'xlsx'],
    );
    final ruta = pick?.files.single.path;
    if (ruta == null || !mounted) return;
    final servicio = DatosExchangeService(ref.read(appDatabaseProvider));
    ImportPreview preview;
    try {
      preview = await servicio.leerArchivoProductos(ruta);
    } catch (e) {
      if (mounted) _mostrarError('No se pudo leer el archivo: $e');
      return;
    }
    if (!mounted) return;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Importar productos'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nuevos: ${preview.nuevos}'),
            Text('Se actualizarán: ${preview.actualizar}'),
            Text('Errores: ${preview.errores.length}'),
            if (preview.errores.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final e in preview.errores.take(10))
                Text(
                  'Fila ${e.fila}: ${e.motivo}',
                  style: const TextStyle(
                    color: AppTheme.accentDanger,
                    fontSize: 12,
                  ),
                ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: preview.validos.isEmpty
                ? null
                : () => Navigator.pop(ctx, true),
            child: const Text('Importar'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    final resumen = await servicio.importarProductos(preview.validos);
    ref.invalidate(catalogoProductosProvider);
    ref.invalidate(categoriasProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Importación completa: ${resumen.nuevos} nuevo(s), '
          '${resumen.actualizados} actualizado(s).',
        ),
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    final catalogo = ref.watch(catalogoProductosProvider);

    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
                            activeThumbColor: AppTheme.accentGreen,
                            onChanged: (v) =>
                                setState(() => _mostrarInactivos = v),
                          ),
                          const Text(
                            'Mostrar inactivos',
                            style: TextStyle(color: Colors.white70),
                          ),
                          const Spacer(),
                          OutlinedButton.icon(
                            onPressed: _mostrarCategorias,
                            icon: const Icon(Icons.category_rounded, size: 18),
                            label: const Text('Categorías'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _importarProductos,
                            icon: const Icon(
                              Icons.upload_file_rounded,
                              size: 18,
                            ),
                            label: const Text('Importar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: catalogo.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No se pudo cargar el catálogo: $e',
                          style: const TextStyle(color: AppTheme.accentDanger),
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
                                  'Stock ${CurrencyUtils.cantidad(p.stockActual)} · '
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
  bool _permiteDecimales = false;
  bool _esFavorito = false;
  int? _proveedorId;
  bool _controlaVencimiento = false;
  DateTime? _fechaVencimiento;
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
    _permiteDecimales = p?.permiteDecimales ?? false;
    _esFavorito = p?.esFavorito ?? false;
    _proveedorId = p?.proveedorId;
    _controlaVencimiento = p?.controlaVencimiento ?? false;
    _fechaVencimiento = p?.fechaVencimiento;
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

  void _guardar() {
    final codigo = _codigo.text.trim();
    final nombre = _nombre.text.trim();
    final descripcion = _descripcion.text.trim();
    final costo = _num(_costo);
    final precio = _num(_precio);
    final stock = _num(_stock);
    final minimo = _num(_minimo);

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
      unidadMedida: _unidad,
      permiteDecimales: _permiteDecimales,
      esFavorito: _esFavorito,
      proveedorId: _proveedorId,
      controlaVencimiento: _controlaVencimiento,
      fechaVencimiento: _fechaVencimiento,
      activo: existente?.activo ?? true,
      version: existente?.version ?? 1,
      createdAt: existente?.createdAt,
    );
    Navigator.of(context).pop(resultado);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existente == null ? 'Nuevo producto' : 'Editar producto',
      ),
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
                      decoration: const InputDecoration(labelText: 'Costo S/'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _precio,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Precio S/'),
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
                initialValue:
                    const [
                      'und',
                      'kg',
                      'g',
                      'L',
                      'm',
                      'paquete',
                    ].contains(_unidad)
                    ? _unidad
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Unidad de medida',
                ),
                items: const [
                  DropdownMenuItem(value: 'und', child: Text('Unidad')),
                  DropdownMenuItem(value: 'kg', child: Text('Kilogramo (kg)')),
                  DropdownMenuItem(value: 'g', child: Text('Gramo (g)')),
                  DropdownMenuItem(value: 'L', child: Text('Litro (L)')),
                  DropdownMenuItem(value: 'm', child: Text('Metro (m)')),
                  DropdownMenuItem(value: 'paquete', child: Text('Paquete')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _unidad = v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Permite decimales (venta fraccionada)'),
                subtitle: const Text('Ej. vender 0.5 kg o 1.25 L exactos.'),
                value: _permiteDecimales,
                onChanged: (v) => setState(() => _permiteDecimales = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Favorito (chip en el POS)'),
                value: _esFavorito,
                onChanged: (v) => setState(() => _esFavorito = v),
              ),
              Consumer(
                builder: (ctx, ref, _) => DropdownButtonFormField<int?>(
                  initialValue: _proveedorId,
                  decoration: const InputDecoration(
                    labelText: 'Proveedor (reposición)',
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Sin proveedor'),
                    ),
                    for (final pr
                        in ref.watch(proveedoresProvider).valueOrNull ??
                            const <Proveedor>[])
                      DropdownMenuItem<int?>(
                        value: pr.id,
                        child: Text(pr.nombre),
                      ),
                  ],
                  onChanged: (v) => setState(() => _proveedorId = v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Controlar vencimiento'),
                subtitle: const Text('Alerta en Inventario (7/15/30 días).'),
                value: _controlaVencimiento,
                onChanged: (v) => setState(() {
                  _controlaVencimiento = v;
                  if (!v) _fechaVencimiento = null;
                }),
              ),
              if (_controlaVencimiento)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      final f = await showDatePicker(
                        context: context,
                        initialDate:
                            _fechaVencimiento ??
                            DateTime.now().add(const Duration(days: 30)),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (f != null) setState(() => _fechaVencimiento = f);
                    },
                    icon: const Icon(Icons.event_rounded, size: 18),
                    label: Text(
                      _fechaVencimiento == null
                          ? 'Elegir fecha de vencimiento'
                          : 'Vence: '
                                '${_fechaVencimiento!.day.toString().padLeft(2, '0')}/'
                                '${_fechaVencimiento!.month.toString().padLeft(2, '0')}/'
                                '${_fechaVencimiento!.year}',
                    ),
                  ),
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
        TextButton(onPressed: _guardar, child: const Text('Guardar')),
      ],
    );
  }
}
