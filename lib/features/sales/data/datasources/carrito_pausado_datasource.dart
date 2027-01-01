import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/sales/domain/entities/carrito_pausado.dart';

/// Persistencia de carritos pausados (Fase 3.3) sobre Drift.
/// Sincronizable: PK texto uuid + remote_id (los triggers encolan solos).
class CarritoPausadoDatasource {
  CarritoPausadoDatasource(this._database);

  final db.AppDatabase _database;
  final Uuid _uuid = const Uuid();

  /// Guarda un carrito nuevo y devuelve su id uuid.
  Future<String> guardar({
    String? etiqueta,
    required List<CarritoPausadoItem> items,
  }) async {
    final id = _uuid.v4();
    await _database
        .into(_database.carritosPausados)
        .insert(
          db.CarritosPausadosCompanion(
            id: Value(id),
            etiqueta: Value(
              (etiqueta == null || etiqueta.trim().isEmpty)
                  ? null
                  : etiqueta.trim(),
            ),
            itemsJson: Value(jsonEncode([for (final i in items) i.toJson()])),
          ),
        );
    return id;
  }

  /// Carritos pausados del más reciente al más antiguo.
  Future<List<CarritoPausado>> listar() async {
    final rows =
        await (_database.select(_database.carritosPausados)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.desc(t.fecha)]))
            .get();
    return rows.map(_toEntity).toList();
  }

  /// Elimina un carrito pausado (el trigger encola el tombstone remoto).
  Future<void> eliminar(String id) async {
    await (_database.delete(
      _database.carritosPausados,
    )..where((t) => t.id.equals(id))).go();
  }

  CarritoPausado _toEntity(db.CarritosPausado row) {
    var items = const <CarritoPausadoItem>[];
    try {
      final decoded = jsonDecode(row.itemsJson);
      if (decoded is List) {
        items = [
          for (final e in decoded)
            if (e is Map<String, dynamic>) CarritoPausadoItem.fromJson(e),
        ];
      }
    } catch (_) {
      // JSON corrupto: el carrito se muestra vacío, nunca rompe la lista.
    }
    return CarritoPausado(
      id: row.id,
      etiqueta: row.etiqueta,
      fecha: row.fecha,
      items: items,
    );
  }
}
