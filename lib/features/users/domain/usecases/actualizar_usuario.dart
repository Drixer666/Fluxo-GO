import 'package:fluxo_go/core/errors/app_exception.dart';
import '../entities/usuario.dart';
import '../repositories/usuario_repository.dart';

/// Caso de uso: actualizar username, rol o actividad de un usuario.
///
/// No toca el PIN (cambio futuro). Protege la continuidad del
/// sistema: no permite desactivar ni degradar al último administrador
/// activo (siempre debe quedar al menos uno para gestionar usuarios,
/// restaurar backups y ajustar stock).
///
/// Lanza [ValidationException] si el usuario no existe, los datos son
/// inválidos o el cambio dejaría al sistema sin administrador.
class ActualizarUsuario {
  final UsuarioRepository _repository;

  ActualizarUsuario(this._repository);

  Future<void> call(Usuario usuario) async {
    final id = usuario.id;
    if (id == null || id <= 0) {
      throw ValidationException('El id de usuario es obligatorio');
    }
    if (!Usuario.roles.contains(usuario.rol)) {
      throw ValidationException("rol debe ser 'admin' o 'cajero'");
    }
    final nombre = usuario.username.trim().toLowerCase();
    if (nombre.length < 3) {
      throw ValidationException(
        'El usuario debe tener al menos 3 caracteres',
      );
    }

    final actual = await _repository.obtenerPorId(id);
    if (actual == null) {
      throw ValidationException('El usuario a actualizar no existe');
    }

    final eraAdmin = actual.esAdmin;
    final dejaDeSerAdmin = eraAdmin && usuario.rol != 'admin';
    final seDesactiva = !usuario.activo;

    if (eraAdmin && (dejaDeSerAdmin || seDesactiva)) {
      final otrosAdmins = (await _repository.listar())
          .where((u) => u.esAdmin && u.activo && u.id != id)
          .length;
      if (otrosAdmins == 0) {
        throw ValidationException(
          'No se puede desactivar ni cambiar el rol al último '
          'administrador activo',
        );
      }
    }

    await _repository.actualizar(
      usuario.copyWith(username: nombre),
    );
  }
}
