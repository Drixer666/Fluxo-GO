import '../entities/producto.dart';

/// Contrato de persistencia y consulta del catálogo de productos.
///
/// No depende de Flutter ni Drift. Su implementación reside en la capa data.
abstract class ProductoRepository {
  /// Crea un producto y devuelve la entidad persistida (con id asignado).
  ///
  /// Lanza [DatabaseException] si el código de barras ya existe u otra
  /// falla de persistencia ocurre.
  Future<Producto> crear(Producto producto);

  /// Actualiza un producto existente (por id) y devuelve el resultado.
  ///
  /// Incrementa `version` y actualiza `updatedAt` en la implementación.
  Future<Producto> actualizar(Producto producto);

  /// Lista productos, por defecto solo activos.
  Future<List<Producto>> listar({bool soloActivos = true});

  /// Busca por código de barras/SKU o nombre (parcial, sin importar
  /// mayúsculas). Query vacía equivale a listar activos.
  Future<List<Producto>> buscar(String query);

  /// Obtiene un producto por su código de barras exacto, si existe.
  Future<Producto?> obtenerPorCodigo(String codigoBarras);

  /// Obtiene un producto por id, si existe.
  Future<Producto?> obtenerPorId(int id);
}
