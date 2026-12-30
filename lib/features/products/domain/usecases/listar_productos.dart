import '../entities/producto.dart';
import '../repositories/producto_repository.dart';

/// Caso de uso: listar productos del catálogo.
///
/// Por defecto solo activos. Sin imports de Flutter ni Drift.
class ListarProductos {
  final ProductoRepository _repository;

  ListarProductos(this._repository);

  Future<List<Producto>> call({bool soloActivos = true}) {
    return _repository.listar(soloActivos: soloActivos);
  }
}
