import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/usuario.dart';
import '../repositories/usuario_repository.dart';

/// Caso de uso: autenticar a un usuario con su PIN.
///
/// Valida que username y PIN no estén vacíos y delega la verificación
/// del hash al repositorio. Lanza:
/// - [ValidationException] si username o PIN están vacíos.
/// - [AuthException] si el usuario no existe, está inactivo o el PIN
///   no coincide (mensajes idénticos para no filtrar qué falló).
class AutenticarUsuario {
  final UsuarioRepository _repository;

  AutenticarUsuario(this._repository);

  Future<Usuario> call(String username, String pin) {
    final nombre = username.trim();
    if (nombre.isEmpty || pin.trim().isEmpty) {
      throw ValidationException('Usuario y PIN son obligatorios');
    }
    return _repository.autenticar(nombre, pin.trim());
  }
}
