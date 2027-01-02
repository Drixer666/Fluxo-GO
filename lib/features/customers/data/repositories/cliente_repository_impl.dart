import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/features/customers/data/datasources/cliente_local_datasource.dart';
import 'package:fluxo_go/features/customers/domain/entities/cliente.dart';
import 'package:fluxo_go/features/customers/domain/repositories/cliente_repository.dart';
import 'package:fluxo_go/licencia/dominio/licencia_guard.dart';

/// Implementación de [ClienteRepository] sobre [ClienteLocalDatasource].
class ClienteRepositoryImpl implements ClienteRepository {
  final ClienteLocalDatasource _datasource;

  ClienteRepositoryImpl(this._datasource);

  @override
  Future<Cliente> crear(Cliente cliente) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.crear(cliente);
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error creando cliente: $e', s);
    }
  }

  @override
  Future<Cliente> actualizar(Cliente cliente) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.actualizar(cliente);
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException(
        'Error actualizando cliente ${cliente.id}: $e',
        s,
      );
    }
  }

  @override
  Future<List<Cliente>> listar({bool soloActivos = true}) async {
    try {
      return await _datasource.listar(soloActivos: soloActivos);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error listando clientes: $e', s);
    }
  }

  @override
  Future<List<Cliente>> buscar(String query) async {
    try {
      return await _datasource.buscar(query);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error buscando clientes: $e', s);
    }
  }

  @override
  Future<Cliente?> obtenerPorTelefono(String telefono) async {
    try {
      return await _datasource.obtenerPorTelefono(telefono);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error obteniendo cliente por teléfono: $e', s);
    }
  }

  @override
  Future<Cliente?> obtenerPorId(int id) async {
    try {
      return await _datasource.obtenerPorId(id);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error obteniendo cliente $id: $e', s);
    }
  }
}
