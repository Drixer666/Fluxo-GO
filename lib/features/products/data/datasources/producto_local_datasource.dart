import 'package:drift/drift.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/products/domain/entities/categoria.dart';
import 'package:fluxo_go/features/products/domain/entities/producto.dart';

/// Implementación local (Drift) de acceso a datos del catálogo.
class ProductoLocalDatasource {
  final db.AppDatabase _database;

  ProductoLocalDatasource(this._database);

  /// Inserta el producto y devuelve la entidad persistida (con id).
  Future<Producto> crear(Producto producto) async {
    final ahora = DateTime.now();
    final id = await _database
        .into(_database.productos)
        .insert(
          db.ProductosCompanion(
            codigoBarras: Value(producto.codigoBarras),
            nombre: Value(producto.nombre),
            descripcion: Value(producto.descripcion),
            precioCosto: Value(producto.precioCosto),
            precioVenta: Value(producto.precioVenta),
            stockActual: Value(producto.stockActual),
            stockMinimo: Value(producto.stockMinimo),
            categoriaId: Value(producto.categoriaId),
            unidadMedida: Value(producto.unidadMedida),
            permiteDecimales: Value(producto.permiteDecimales),
            esFavorito: Value(producto.esFavorito),
            proveedorId: Value(producto.proveedorId),
            controlaVencimiento: Value(producto.controlaVencimiento),
            fechaVencimiento: Value(producto.fechaVencimiento),
            proveedorId: Value(producto.proveedorId),
            controlaVencimiento: Value(producto.controlaVencimiento),
            fechaVencimiento: Value(producto.fechaVencimiento),
            activo: Value(producto.activo),
            version: Value(producto.version),
            createdAt: Value(ahora),
            updatedAt: Value(ahora),
          ),
        );

    final row = await (_database.select(
      _database.productos,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) {
      throw DatabaseException('No se pudo obtener el producto creado');
    }
    return _toEntity(row);
  }

  /// Actualiza todos los campos mutables; incrementa `version`.
  Future<Producto> actualizar(Producto producto) async {
    final id = producto.id;
    if (id == null) {
      throw DatabaseException('Se requiere id para actualizar el producto');
    }

    final existente = await (_database.select(
      _database.productos,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (existente == null) {
      throw DatabaseException('Producto no encontrado: id=$id');
    }

    await (_database.update(
      _database.productos,
    )..where((t) => t.id.equals(id))).write(
      db.ProductosCompanion(
        codigoBarras: Value(producto.codigoBarras),
        nombre: Value(producto.nombre),
        descripcion: Value(producto.descripcion),
        precioCosto: Value(producto.precioCosto),
        precioVenta: Value(producto.precioVenta),
        stockActual: Value(producto.stockActual),
        stockMinimo: Value(producto.stockMinimo),
        categoriaId: Value(producto.categoriaId),
        unidadMedida: Value(producto.unidadMedida),
        permiteDecimales: Value(producto.permiteDecimales),
        esFavorito: Value(producto.esFavorito),
        activo: Value(producto.activo),
        version: Value(existente.version + 1),
        updatedAt: Value(DateTime.now()),
      ),
    );

    final row = await (_database.select(
      _database.productos,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) {
      throw DatabaseException('No se pudo obtener el producto actualizado');
    }
    return _toEntity(row);
  }

  /// Lista productos; por defecto solo activos.
  Future<List<Producto>> listar({bool soloActivos = true}) async {
    final query = _database.select(_database.productos);
    if (soloActivos) {
      query.where((t) => t.activo.equals(true));
    }
    final rows = await query.get();
    return rows.map(_toEntity).toList();
  }

  /// Busca por SKU/código de barras o nombre (parcial). Solo activos.
  Future<List<Producto>> buscar(String query) async {
    final patron = '%${query.trim()}%';
    final rows =
        await (_database.select(_database.productos)..where(
              (t) =>
                  (t.codigoBarras.like(patron) | t.nombre.like(patron)) &
                  t.activo.equals(true),
            ))
            .get();
    return rows.map(_toEntity).toList();
  }

  /// Obtiene por código de barras exacto (sin importar espacios extremos).
  Future<Producto?> obtenerPorCodigo(String codigoBarras) async {
    final row =
        await (_database.select(_database.productos)
              ..where((t) => t.codigoBarras.equals(codigoBarras.trim())))
            .getSingleOrNull();
    return row == null ? null : _toEntity(row);
  }

  /// Obtiene por id, si existe.
  Future<Producto?> obtenerPorId(int id) async {
    final row = await (_database.select(
      _database.productos,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toEntity(row);
  }

  // ===========================================================================
  // Categorías (Fase 3.2)
  // ===========================================================================

  /// Categorías ordenadas por `orden` (activas primero si [soloActivas]).
  Future<List<Categoria>> listarCategorias({bool soloActivas = false}) async {
    final rows =
        await (_database.select(_database.categorias)..orderBy([
              (t) => OrderingTerm.asc(t.orden),
              (t) => OrderingTerm.asc(t.id),
            ]))
            .get();
    return rows
        .where((r) => !soloActivas || r.activo)
        .map(_toCategoria)
        .toList();
  }

  Future<Categoria> crearCategoria(String nombre, {String? colorHex}) async {
    final actuales = await listarCategorias();
    final id = await _database
        .into(_database.categorias)
        .insert(
          db.CategoriasCompanion(
            nombre: Value(nombre.trim()),
            colorHex: Value(colorHex),
            orden: Value(
              actuales.fold<int>(0, (m, c) => c.orden > m ? c.orden : m) + 1,
            ),
          ),
        );
    final row = await (_database.select(
      _database.categorias,
    )..where((t) => t.id.equals(id))).getSingle();
    return _toCategoria(row);
  }

  Future<void> actualizarCategoria(
    int id, {
    String? nombre,
    String? colorHex,
    bool? activo,
  }) async {
    await (_database.update(
      _database.categorias,
    )..where((t) => t.id.equals(id))).write(
      db.CategoriasCompanion(
        nombre: nombre == null ? const Value.absent() : Value(nombre.trim()),
        colorHex: colorHex == null ? const Value.absent() : Value(colorHex),
        activo: activo == null ? const Value.absent() : Value(activo),
      ),
    );
  }

  /// Mueve la categoría un lugar (intercambia `orden` con la vecina).
  Future<void> moverCategoria(int id, int direccion) async {
    final lista = await listarCategorias();
    final idx = lista.indexWhere((c) => c.id == id);
    if (idx < 0) return;
    final destino = idx + direccion;
    if (destino < 0 || destino >= lista.length) return;
    final a = lista[idx];
    final b = lista[destino];
    await (_database.update(_database.categorias)
          ..where((t) => t.id.equals(id)))
        .write(db.CategoriasCompanion(orden: Value(b.orden)));
    await (_database.update(_database.categorias)
          ..where((t) => t.id.equals(b.id!)))
        .write(db.CategoriasCompanion(orden: Value(a.orden)));
  }

  Categoria _toCategoria(db.Categoria row) {
    return Categoria(
      id: row.id,
      nombre: row.nombre,
      colorHex: row.colorHex,
      activo: row.activo,
      orden: row.orden,
    );
  }

  Producto _toEntity(db.Producto row) {
    return Producto(
      id: row.id,
      codigoBarras: row.codigoBarras,
      nombre: row.nombre,
      descripcion: row.descripcion,
      precioCosto: row.precioCosto,
      precioVenta: row.precioVenta,
      stockActual: row.stockActual,
      stockMinimo: row.stockMinimo,
      categoriaId: row.categoriaId,
      unidadMedida: row.unidadMedida,
      permiteDecimales: row.permiteDecimales,
      esFavorito: row.esFavorito,
      proveedorId: row.proveedorId,
      controlaVencimiento: row.controlaVencimiento,
      fechaVencimiento: row.fechaVencimiento,
      activo: row.activo,
      version: row.version,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}
