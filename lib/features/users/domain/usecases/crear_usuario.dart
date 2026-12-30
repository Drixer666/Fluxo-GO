import 'package:fluxo_go/core/errors/app_exception.dart';
import '../entities/usuario.dart';
import '../repositories/usuario_repository.dart';

/// Caso de uso: crear un usuario con su PIN.
///
/// Validaciones de dominio (sin Flutter ni Drift):
/// - `username`: tras trim y lowercase, al menos 3 caracteres.
///   Se normaliza a lowercase para evitar duplicados case-insensitive.
/// - `rol`: debe ser 'admin' o 'cajero'.
/// - `pin`: entre 4 y 8 dígitos numéricos.
///
/// El hasheo del PIN (`SHA-256("username:pin")`) vive en la capa data.
/// Lanza [ValidationException] si alguna regla falla o el username
/// ya existe; [DatabaseException] si la inserción falla.
class CrearUsuario {
  final UsuarioRepository _repository;

  CrearUsuario(this._repository);

  Future<Usuario> call({
    required String username,
    required String rol,
    required String pin,
    bool activo = true,
  }) {
    final nombre = username.trim().toLowerCase();
    if (nombre.length < 3) {
      throw ValidationException(
        'El usuario debe tener al menos 3 caracteres',
      );
    }
    if (!Usuario.roles.contains(rol)) {
      throw ValidationException("rol debe ser 'admin' o 'cajero'");
    }
    validarPin(pin);

    return _repository.crear(
      Usuario(username: nombre, rol: rol, activo: activo),
      pin,
    );
  }

  /// Valida un PIN (reutilizado por otros casos de uso futuros).
  static void validarPin(String pin) {
    final limpio = pin.trim();
    final esNumero = limpio.isNotEmpty &&
        limpio.split('').every((c) => '0123456789'.contains(c));
    if (limpio.length < 4 || limpio.length > 8 || !esNumero) {
      throw ValidationException(
        'El PIN debe tener entre 4 y 8 dígitos numéricos',
      );
    }
  }
}
