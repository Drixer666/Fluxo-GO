import '../entities/usuario.dart';

/// Contrato del repositorio de usuarios.
///
/// La implementación (capa data) se encarga del hash del PIN y del
/// mapeo Drift; el dominio solo maneja la entidad [Usuario].
abstract class UsuarioRepository {
  /// Todos los usuarios ordenados por username.
  Future<List<Usuario>> listar();

  /// Usuario por nombre (case-insensitive), o `null` si no existe.
  Future<Usuario?> obtenerPorUsername(String username);

  /// Usuario por id, o `null` si no existe.
  Future<Usuario?> obtenerPorId(int id);

  /// Crea el usuario con su PIN (ya hasheado por la implementación).
  /// Lanza [ValidationException] si el username ya existe o los datos
  /// son inválidos.
  Future<Usuario> crear(Usuario usuario, String pin);

  /// Actualiza username, rol y actividad (el PIN no se toca aquí).
  Future<void> actualizar(Usuario usuario);

  /// Verifica credenciales y devuelve el usuario si coinciden.
  /// Lanza [AuthException] si el usuario no existe, está inactivo o
  /// el PIN no coincide.
  Future<Usuario> autenticar(String username, String pin);
}
