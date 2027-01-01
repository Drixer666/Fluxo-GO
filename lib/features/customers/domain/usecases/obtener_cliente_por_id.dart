import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/cliente.dart';
import '../repositories/cliente_repository.dart';

/// Caso de uso: obtener un cliente por su id.
///
/// Se usa en el detalle de venta para mostrar el nombre del cliente
/// en ventas fiadas (la venta guarda `clienteId`, no el nombre).
class ObtenerClientePorId {
  final ClienteRepository _repository;

  ObtenerClientePorId(this._repository);

  /// Retorna el [Cliente] o `null` si no existe.
  ///
  /// Lanza [ValidationException] si el id no es positivo.
  Future<Cliente?> call(int id) {
    if (id <= 0) {
      throw ValidationException('El id de cliente debe ser mayor a 0');
    }
    return _repository.obtenerPorId(id);
  }
}
