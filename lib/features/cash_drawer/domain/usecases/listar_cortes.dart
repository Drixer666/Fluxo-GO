import '../entities/corte_caja.dart';
import '../repositories/caja_repository.dart';

/// Caso de uso: listar cortes de caja registrados (recientes primero).
class ListarCortes {
  final CajaRepository _repository;

  ListarCortes(this._repository);

  Future<List<CorteCaja>> call() => _repository.listarCortes();
}
