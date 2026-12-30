import 'package:drift/drift.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/customers/domain/entities/cliente.dart';

/// Implementación local (Drift) de acceso a datos de clientes.
class ClienteLocalDatasource {
  final db.AppDatabase _database;

  ClienteLocalDatasource(this._database);

  /// Inserta el cliente y devuelve la entidad persistida (con id).
  Future<Cliente> crear(Cliente cliente) async {
    final id = await _database.into(_database.clientes).insert(
          db.ClientesCompanion(
            nombre: Value(cliente.nombre),
            telefono: Value(cliente.telefono),
            direccion: Value(cliente.direccion),
            creditoDisponible: Value(cliente.creditoDisponible),
            deudaTotal: Value(cliente.deudaTotal),
            activo: Value(cliente.activo),
            createdAt: Value(DateTime.now()),
          ),
        );

    final row = await (_database.select(_database.clientes)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw DatabaseException('No se pudo obtener el cliente creado');
    }
    return _toEntity(row);
  }

  /// Actualiza los campos mutables del cliente indicado por id.
  Future<Cliente> actualizar(Cliente cliente) async {
    final id = cliente.id;
    if (id == null) {
      throw DatabaseException('Se requiere id para actualizar el cliente');
    }

    final existente =
        await (_database.select(_database.clientes)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    if (existente == null) {
      throw DatabaseException('Cliente no encontrado: id=$id');
    }

    await (_database.update(_database.clientes)
          ..where((t) => t.id.equals(id)))
        .write(
      db.ClientesCompanion(
        nombre: Value(cliente.nombre),
        telefono: Value(cliente.telefono),
        direccion: Value(cliente.direccion),
        creditoDisponible: Value(cliente.creditoDisponible),
        deudaTotal: Value(cliente.deudaTotal),
        activo: Value(cliente.activo),
      ),
    );

    final row =
        await (_database.select(_database.clientes)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    if (row == null) {
      throw DatabaseException('No se pudo obtener el cliente actualizado');
    }
    return _toEntity(row);
  }

  /// Lista clientes; por defecto solo activos.
  Future<List<Cliente>> listar({bool soloActivos = true}) async {
    final query = _database.select(_database.clientes);
    if (soloActivos) {
      query.where((t) => t.activo.equals(true));
    }
    final rows = await query.get();
    return rows.map(_toEntity).toList();
  }

  /// Busca por nombre o teléfono (parcial, sin importar mayúsculas).
  ///
  /// Se filtra en Dart sobre los activos porque `telefono` es nullable
  /// y el catálogo local es pequeño; evita `like` sobre columnas nulas.
  Future<List<Cliente>> buscar(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return listar(soloActivos: true);

    final activos = await listar(soloActivos: true);
    return activos.where((c) {
      final porNombre = c.nombre.toLowerCase().contains(q);
      final porTelefono = (c.telefono ?? '').toLowerCase().contains(q);
      return porNombre || porTelefono;
    }).toList();
  }

  /// Primer cliente con ese teléfono exacto (no es UNIQUE en BD).
  Future<Cliente?> obtenerPorTelefono(String telefono) async {
    final rows = await (_database.select(_database.clientes)
          ..where((t) => t.telefono.equals(telefono.trim())))
        .get();
    return rows.isEmpty ? null : _toEntity(rows.first);
  }

  /// Cliente por id, si existe.
  Future<Cliente?> obtenerPorId(int id) async {
    final row =
        await (_database.select(_database.clientes)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    return row == null ? null : _toEntity(row);
  }

  Cliente _toEntity(db.Cliente row) {
    return Cliente(
      id: row.id,
      nombre: row.nombre,
      telefono: row.telefono,
      direccion: row.direccion,
      creditoDisponible: row.creditoDisponible,
      deudaTotal: row.deudaTotal,
      activo: row.activo,
      createdAt: row.createdAt,
    );
  }
}
