import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/cliente.dart';
import '../repositories/cliente_repository.dart';
import 'crear_cliente.dart';

/// Caso de uso: actualizar un cliente existente (exige id válido).
class ActualizarCliente {
  final ClienteRepository _repository;

  ActualizarCliente(this._repository);

  Future<Cliente> call(Cliente cliente) async {
    final id = cliente.id;
    if (id == null || id <= 0) {
      throw ValidationException(
        'Se requiere un id válido para actualizar el cliente',
      );
    }

    final normalizado = Cliente(
      id: id,
      nombre: cliente.nombre.trim(),
      telefono: _vacioANull(cliente.telefono),
      direccion: _vacioANull(cliente.direccion),
      creditoDisponible: cliente.creditoDisponible,
      deudaTotal: cliente.deudaTotal,
      activo: cliente.activo,
      createdAt: cliente.createdAt,
    );
    CrearCliente.validar(normalizado);
    return _repository.actualizar(normalizado);
  }

  static String? _vacioANull(String? valor) {
    final limpio = valor?.trim();
    return (limpio == null || limpio.isEmpty) ? null : limpio;
  }
}
