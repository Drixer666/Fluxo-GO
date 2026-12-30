import '../entities/usuario.dart';
import '../repositories/usuario_repository.dart';

/// Caso de uso: listar todos los usuarios (ordenados por username).
///
/// Consulta de lectura; no modifica datos. Lo consume la pantalla de
/// usuarios (admin) y el diálogo de PIN (para elegir usuario).
class ListarUsuarios {
  final UsuarioRepository _repository;

  ListarUsuarios(this._repository);

  Future<List<Usuario>> call() => _repository.listar();
}
