import '../../domain/entities/usuario.dart';
import '../../domain/repositories/usuario_repository.dart';
import '../datasources/usuario_local_datasource.dart';

/// Implementación local (Drift/SQLite) del repositorio de usuarios.
///
/// Delega en [UsuarioLocalDatasource], que concentra el hash del PIN
/// y el mapeo de filas.
class UsuarioRepositoryImpl implements UsuarioRepository {
  final UsuarioLocalDatasource _datasource;

  UsuarioRepositoryImpl(this._datasource);

  @override
  Future<List<Usuario>> listar() => _datasource.listar();

  @override
  Future<Usuario?> obtenerPorUsername(String username) =>
      _datasource.obtenerPorUsername(username);

  @override
  Future<Usuario?> obtenerPorId(int id) => _datasource.obtenerPorId(id);

  @override
  Future<Usuario> crear(Usuario usuario, String pin) =>
      _datasource.crear(usuario, pin);

  @override
  Future<void> actualizar(Usuario usuario) => _datasource.actualizar(usuario);

  @override
  Future<Usuario> autenticar(String username, String pin) =>
      _datasource.autenticar(username, pin);
}
