import '../entities/cliente.dart';
import '../repositories/cliente_repository.dart';

/// Caso de uso: buscar clientes por nombre o teléfono.
/// Query vacía equivale a listar los activos.
class BuscarClientes {
  final ClienteRepository _repository;

  BuscarClientes(this._repository);

  Future<List<Cliente>> call(String query) {
    final normalizada = query.trim();
    if (normalizada.isEmpty) {
      return _repository.listar(soloActivos: true);
    }
    return _repository.buscar(normalizada);
  }
}
