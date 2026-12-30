import 'package:fluxo_go/core/errors/app_exception.dart';
import '../entities/producto.dart';
import '../repositories/producto_repository.dart';

/// Caso de uso: actualizar un producto existente del catálogo.
///
/// Exige id válido y aplica las mismas validaciones que la creación.
/// Sin imports de Flutter ni Drift.
class ActualizarProducto {
  final ProductoRepository _repository;

  ActualizarProducto(this._repository);

  Future<Producto> call(Producto producto) async {
    final id = producto.id;
    if (id == null || id <= 0) {
      throw ValidationException(
        'Se requiere un id válido para actualizar el producto',
      );
    }

    final normalizado = producto.copyWith(
      codigoBarras: producto.codigoBarras.trim(),
      nombre: producto.nombre.trim(),
    );
    _validar(normalizado);
    return _repository.actualizar(normalizado);
  }

  static void _validar(Producto producto) {
    if (producto.codigoBarras.isEmpty) {
      throw ValidationException(
        'El código de barras/SKU es obligatorio',
      );
    }
    if (producto.nombre.isEmpty) {
      throw ValidationException('El nombre del producto es obligatorio');
    }
    if (producto.nombre.length > 200) {
      throw ValidationException('El nombre no puede superar 200 caracteres');
    }
    if (producto.precioCosto < 0) {
      throw ValidationException('El precio de costo no puede ser negativo');
    }
    if (producto.precioVenta < 0) {
      throw ValidationException('El precio de venta no puede ser negativo');
    }
    if (producto.stockMinimo < 0) {
      throw ValidationException('El stock mínimo no puede ser negativo');
    }
  }
}
