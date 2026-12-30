import '../entities/producto.dart';
import '../repositories/producto_repository.dart';

/// Caso de uso: buscar productos por SKU/código de barras o nombre.
///
/// La búsqueda es parcial y no distingue mayúsculas en la implementación.
/// Una consulta vacía equivale a listar los productos activos.
/// Sin imports de Flutter ni Drift.
class BuscarProductos {
  final ProductoRepository _repository;

  BuscarProductos(this._repository);

  Future<List<Producto>> call(String query) {
    final normalizada = query.trim();
    if (normalizada.isEmpty) {
      return _repository.listar(soloActivos: true);
    }
    return _repository.buscar(normalizada);
  }
}
