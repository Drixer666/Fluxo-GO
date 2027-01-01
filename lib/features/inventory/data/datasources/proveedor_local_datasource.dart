import 'package:drift/drift.dart';

import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/inventory/domain/entities/proveedor.dart';

/// Proveedores sobre Drift (Fase 4.2). Sincronizables: los triggers de
/// la `sync_queue` encolan cada cambio solo.
class ProveedorLocalDatasource {
  ProveedorLocalDatasource(this._database);

  final db.AppDatabase _database;

  Future<List<Proveedor>> listar() async {
    final rows =
        await (_database.select(_database.proveedores)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.nombre)]))
            .get();
    return rows.map(_toEntity).toList();
  }

  Future<Proveedor> crear({
    required String nombre,
    String? telefono,
    String? nota,
  }) async {
    final limpio = nombre.trim();
    if (limpio.isEmpty) {
      throw ValidationException('Escribe el nombre del proveedor.');
    }
    final id = await _database
        .into(_database.proveedores)
        .insert(
          db.ProveedoresCompanion(
            nombre: Value(limpio),
            telefono: Value(
              (telefono == null || telefono.trim().isEmpty)
                  ? null
                  : telefono.trim(),
            ),
            nota: Value(
              (nota == null || nota.trim().isEmpty) ? null : nota.trim(),
            ),
          ),
        );
    final row = await (_database.select(
      _database.proveedores,
    )..where((t) => t.id.equals(id))).getSingle();
    return _toEntity(row);
  }

  Future<void> actualizar(
    int id, {
    String? nombre,
    String? telefono,
    String? nota,
  }) async {
    await (_database.update(
      _database.proveedores,
    )..where((t) => t.id.equals(id))).write(
      db.ProveedoresCompanion(
        nombre: nombre == null ? const Value.absent() : Value(nombre.trim()),
        telefono: telefono == null
            ? const Value.absent()
            : Value(telefono.trim()),
        nota: nota == null ? const Value.absent() : Value(nota.trim()),
      ),
    );
  }

  Proveedor _toEntity(db.Proveedore row) {
    return Proveedor(
      id: row.id,
      nombre: row.nombre,
      telefono: row.telefono,
      nota: row.nota,
    );
  }
}
