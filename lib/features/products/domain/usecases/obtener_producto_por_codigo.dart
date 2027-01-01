import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/producto.dart';
import '../repositories/producto_repository.dart';

/// Caso de uso: obtener un producto por código de barras/SKU exacto.
///
/// Lo usan el lector HID (enter tras teclear el código) y la cámara
/// para agregar directo al carrito cuando hay coincidencia exacta.
class ObtenerProductoPorCodigo {
  final ProductoRepository _repository;

  ObtenerProductoPorCodigo(this._repository);

  Future<Producto?> call(String codigoBarras) {
    final limpio = codigoBarras.trim();
    if (limpio.isEmpty) {
      throw ValidationException('El código de barras es obligatorio');
    }
    return _repository.obtenerPorCodigo(limpio);
  }
}
