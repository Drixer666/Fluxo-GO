import 'package:fluxo_go/core/errors/app_exception.dart';
import '../entities/cliente.dart';
import '../repositories/cliente_repository.dart';

/// Caso de uso: crear un cliente.
///
/// Normaliza nombre/teléfono/dirección (trim; vacío → null en
/// teléfono/dirección) y valida antes de persistir.
class CrearCliente {
  final ClienteRepository _repository;

  CrearCliente(this._repository);

  Future<Cliente> call(Cliente cliente) async {
    final normalizado = _normalizar(cliente);
    validar(normalizado);
    return _repository.crear(normalizado);
  }

  static Cliente _normalizar(Cliente cliente) {
    return Cliente(
      id: cliente.id,
      nombre: cliente.nombre.trim(),
      telefono: _vacioANull(cliente.telefono),
      direccion: _vacioANull(cliente.direccion),
      creditoDisponible: cliente.creditoDisponible,
      deudaTotal: cliente.deudaTotal,
      activo: cliente.activo,
      createdAt: cliente.createdAt,
    );
  }

  static String? _vacioANull(String? valor) {
    final limpio = valor?.trim();
    return (limpio == null || limpio.isEmpty) ? null : limpio;
  }

  static void validar(Cliente cliente) {
    if (cliente.nombre.isEmpty) {
      throw ValidationException('El nombre del cliente es obligatorio');
    }
    if (cliente.nombre.length > 200) {
      throw ValidationException('El nombre no puede superar 200 caracteres');
    }
    if (cliente.creditoDisponible < 0) {
      throw ValidationException(
        'El crédito disponible no puede ser negativo',
      );
    }
    if (cliente.deudaTotal < 0) {
      throw ValidationException('La deuda total no puede ser negativa');
    }
  }
}
