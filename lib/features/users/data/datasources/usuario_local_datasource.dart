import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as db;

import '../../domain/entities/usuario.dart';

/// Hash del PIN: `SHA-256("username:pin")` con username normalizado.
///
/// Ligado al username para que el mismo PIN produzca hashes distintos
/// en cuentas diferentes. El esquema v1 no tiene columna `salt`; para
/// una app local offline esto es suficiente y determinista (la
/// verificación no necesita estado extra).
String hashPin(String username, String pin) {
  final normalizado = username.trim().toLowerCase();
  return sha256.convert(utf8.encode('$normalizado:$pin')).toString();
}

/// Acceso Drift a la tabla `usuarios`.
///
/// Patrones del proyecto: `where()` siempre en cascada (`..where()`),
/// tipos de fila inferidos (el nombre de la clase generada no se
/// escribe nunca), companion `UsuariosCompanion`.
class UsuarioLocalDatasource {
  final db.AppDatabase _database;

  UsuarioLocalDatasource(this._database);

  Future<List<Usuario>> listar() async {
    final rows = await _database.select(_database.usuarios).get();
    return rows
        .map(
          (row) => Usuario(
            id: row.id,
            username: row.username,
            rol: row.rol,
            activo: row.activo,
            createdAt: row.createdAt,
          ),
        )
        .toList()
      ..sort((a, b) => a.username.compareTo(b.username));
  }

  Future<Usuario?> obtenerPorUsername(String username) async {
    final row =
        await (_database.select(_database.usuarios)
              ..where((t) => t.username.equals(username.trim().toLowerCase())))
            .getSingleOrNull();
    if (row == null) return null;
    return Usuario(
      id: row.id,
      username: row.username,
      rol: row.rol,
      activo: row.activo,
      createdAt: row.createdAt,
    );
  }

  Future<Usuario?> obtenerPorId(int id) async {
    final row = await (_database.select(
      _database.usuarios,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    return Usuario(
      id: row.id,
      username: row.username,
      rol: row.rol,
      activo: row.activo,
      createdAt: row.createdAt,
    );
  }

  Future<Usuario> crear(Usuario usuario, String pin) async {
    final username = usuario.username.trim().toLowerCase();

    final existente = await obtenerPorUsername(username);
    if (existente != null) {
      throw ValidationException(
        'Ya existe un usuario con el nombre "$username"',
      );
    }

    final id = await _database
        .into(_database.usuarios)
        .insert(
          db.UsuariosCompanion(
            username: Value(username),
            rol: Value(usuario.rol),
            pinHash: Value(hashPin(username, pin)),
            activo: Value(usuario.activo),
          ),
        );

    final row = await (_database.select(
      _database.usuarios,
    )..where((t) => t.id.equals(id))).getSingle();
    return Usuario(
      id: row.id,
      username: row.username,
      rol: row.rol,
      activo: row.activo,
      createdAt: row.createdAt,
    );
  }

  Future<void> actualizar(Usuario usuario) async {
    final id = usuario.id;
    if (id == null) {
      throw ValidationException('Falta el id del usuario a actualizar');
    }
    await (_database.update(
      _database.usuarios,
    )..where((t) => t.id.equals(id))).write(
      db.UsuariosCompanion(
        username: Value(usuario.username.trim().toLowerCase()),
        rol: Value(usuario.rol),
        activo: Value(usuario.activo),
      ),
    );
  }

  Future<Usuario> autenticar(String username, String pin) async {
    final row =
        await (_database.select(_database.usuarios)
              ..where((t) => t.username.equals(username.trim().toLowerCase())))
            .getSingleOrNull();

    if (row == null) {
      throw AuthException('Usuario o PIN incorrectos');
    }
    if (!row.activo) {
      throw AuthException('El usuario está inactivo');
    }
    if (row.pinHash != hashPin(username, pin)) {
      // Mismo mensaje que "no existe": no filtrar qué falló.
      throw AuthException('Usuario o PIN incorrectos');
    }
    return Usuario(
      id: row.id,
      username: row.username,
      rol: row.rol,
      activo: row.activo,
      createdAt: row.createdAt,
    );
  }
}
