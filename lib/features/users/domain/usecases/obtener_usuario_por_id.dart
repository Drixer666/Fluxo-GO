import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/usuario.dart';
import '../repositories/usuario_repository.dart';

/// Caso de uso: obtener un usuario por su id.
///
/// Se usa para resolver el nombre del cajero en el ticket de venta
/// (la venta guarda `usuarioId`, no el nombre).
class ObtenerUsuarioPorId {
  final UsuarioRepository _repository;

  ObtenerUsuarioPorId(this._repository);

  /// Retorna el [Usuario] o `null` si no existe.
  ///
  /// Lanza [ValidationException] si el id no es positivo.
  Future<Usuario?> call(int id) {
    if (id <= 0) {
      throw ValidationException('El id de usuario debe ser mayor a 0');
    }
    return _repository.obtenerPorId(id);
  }
}
