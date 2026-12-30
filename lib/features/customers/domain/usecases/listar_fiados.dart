import '../entities/fiado_credito.dart';
import '../repositories/fiado_repository.dart';

/// Caso de uso: listar fiados con filtros opcionales.
class ListarFiados {
  final FiadoRepository _repository;

  ListarFiados(this._repository);

  Future<List<FiadoCredito>> call({int? clienteId, String? estado}) {
    return _repository.listar(clienteId: clienteId, estado: estado);
  }
}
