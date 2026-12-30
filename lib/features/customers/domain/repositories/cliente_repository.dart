import '../entities/cliente.dart';

/// Contrato de persistencia de clientes. Sin Flutter ni Drift.
abstract class ClienteRepository {
  /// Crea un cliente y devuelve el persistido (con id).
  Future<Cliente> crear(Cliente cliente);

  /// Actualiza un cliente existente (por id).
  Future<Cliente> actualizar(Cliente cliente);

  /// Lista clientes; por defecto solo activos.
  Future<List<Cliente>> listar({bool soloActivos = true});

  /// Busca por nombre o teléfono (parcial, sin importar mayúsculas).
  /// Query vacía equivale a listar activos.
  Future<List<Cliente>> buscar(String query);

  /// Primer cliente con ese teléfono exacto, si existe.
  ///
  /// `telefono` no es UNIQUE en BD: si hubiera duplicados se devuelve
  /// el primero; el autoguardado evita crearlos en el flujo normal.
  Future<Cliente?> obtenerPorTelefono(String telefono);

  /// Cliente por id, si existe.
  Future<Cliente?> obtenerPorId(int id);
}
