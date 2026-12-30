import 'package:fluxo_go/core/errors/app_exception.dart';
import '../entities/producto.dart';
import '../repositories/producto_repository.dart';

/// Caso de uso: crear un producto en el catálogo.
///
/// Normaliza código y nombre (trim) y valida reglas de dominio antes de
/// delegar a la persistencia. Sin imports de Flutter ni Drift.
class CrearProducto {
  final ProductoRepository _repository;

  CrearProducto(this._repository);

  Future<Producto> call(Producto producto) async {
    final normalizado = producto.copyWith(
      codigoBarras: producto.codigoBarras.trim(),
      nombre: producto.nombre.trim(),
    );
    _validar(normalizado);
    return _repository.crear(normalizado);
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
