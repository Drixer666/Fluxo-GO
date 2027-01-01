import 'package:drift/drift.dart';

import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/ai_assistant/domain/entities/ai_message.dart';

/// Historial local del Asistente IA sobre la tabla `ai_messages`.
///
/// Tabla SOLO LOCAL (no sincronizada, ver app_database.dart): el
/// historial de conversaciones vive en este dispositivo y se puede
/// limpiar en cualquier momento sin afectar la sincronización.
class AiMessagesDatasource {
  AiMessagesDatasource(this._database);

  final db.AppDatabase _database;

  /// Inserta un mensaje (usuario o asistente) y lo devuelve con id.
  Future<AiMessage> agregar({
    required String role,
    required String content,
    String? modelo,
    String? fuentes,
  }) async {
    final id = await _database
        .into(_database.aiMessages)
        .insert(
          db.AiMessagesCompanion(
            role: Value(role),
            content: Value(content),
            modelo: modelo == null ? const Value.absent() : Value(modelo),
            fuentes: fuentes == null ? const Value.absent() : Value(fuentes),
          ),
        );
    final row = await (_database.select(
      _database.aiMessages,
    )..where((t) => t.id.equals(id))).getSingle();
    return _toEntity(row);
  }

  /// Historial completo (más viejo → más nuevo), limitado a [limite]
  /// mensajes tomadas del FINAL (los más recientes).
  Future<List<AiMessage>> listar({int limite = 200}) async {
    final rows =
        await (_database.select(_database.aiMessages)
              ..orderBy([(t) => OrderingTerm.desc(t.id)])
              ..limit(limite))
            .get();
    return rows.reversed.map(_toEntity).toList();
  }

  /// Vacía el historial completo (botón "Limpiar historial" de la UI).
  Future<void> limpiar() async {
    await _database.delete(_database.aiMessages).go();
  }

  AiMessage _toEntity(db.AiMessage row) => AiMessage(
    id: row.id,
    role: row.role,
    content: row.content,
    modelo: row.modelo,
    fuentes: row.fuentes,
    createdAt: row.createdAt,
  );
}
