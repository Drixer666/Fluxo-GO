import '../entities/cliente.dart';
import '../repositories/cliente_repository.dart';

/// Caso de uso: listar clientes (activos por defecto).
class ListarClientes {
  final ClienteRepository _repository;

  ListarClientes(this._repository);

  Future<List<Cliente>> call({bool soloActivos = true}) {
    return _repository.listar(soloActivos: soloActivos);
  }
}
