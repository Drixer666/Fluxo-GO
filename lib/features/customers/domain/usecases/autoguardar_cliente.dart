import 'package:fluxo_go/core/errors/app_exception.dart';
import '../entities/cliente.dart';
import '../repositories/cliente_repository.dart';

/// Caso de uso: autoguardado de cliente por teléfono al cobrar a crédito.
///
/// Si ya existe un cliente con ese teléfono exacto, lo devuelve tal cual.
/// Si no, crea uno nuevo con los datos capturados en el POS.
/// Teléfono vacío/nulo: se crea sin deduplicar (el teléfono es nullable
/// y no único en BD).
class AutoguardarClientePorTelefono {
  final ClienteRepository _repository;

  AutoguardarClientePorTelefono(this._repository);

  Future<Cliente> call({required String nombre, String? telefono}) async {
    final nombreLimpio = nombre.trim();
    if (nombreLimpio.isEmpty) {
      throw ValidationException('El nombre del cliente es obligatorio');
    }
    if (nombreLimpio.length > 200) {
      throw ValidationException('El nombre no puede superar 200 caracteres');
    }

    final telefonoLimpio = telefono?.trim();
    final tel = (telefonoLimpio == null || telefonoLimpio.isEmpty)
        ? null
        : telefonoLimpio;

    if (tel != null) {
      final existente = await _repository.obtenerPorTelefono(tel);
      if (existente != null) return existente;
    }

    return _repository.crear(
      Cliente(nombre: nombreLimpio, telefono: tel),
    );
  }
}
