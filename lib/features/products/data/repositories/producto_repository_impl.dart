import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/features/products/data/datasources/producto_local_datasource.dart';
import 'package:fluxo_go/features/products/domain/entities/producto.dart';
import 'package:fluxo_go/features/products/domain/repositories/producto_repository.dart';
import 'package:fluxo_go/licencia/dominio/licencia_guard.dart';

/// Implementación de [ProductoRepository] sobre [ProductoLocalDatasource].
class ProductoRepositoryImpl implements ProductoRepository {
  final ProductoLocalDatasource _datasource;

  ProductoRepositoryImpl(this._datasource);

  @override
  Future<Producto> crear(Producto producto) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.crear(producto);
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error creando producto: $e', s);
    }
  }

  @override
  Future<Producto> actualizar(Producto producto) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.actualizar(producto);
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException(
        'Error actualizando producto ${producto.id}: $e',
        s,
      );
    }
  }

  @override
  Future<List<Producto>> listar({bool soloActivos = true}) async {
    try {
      return await _datasource.listar(soloActivos: soloActivos);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error listando productos: $e', s);
    }
  }

  @override
  Future<List<Producto>> buscar(String query) async {
    try {
      return await _datasource.buscar(query);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error buscando productos: $e', s);
    }
  }

  @override
  Future<Producto?> obtenerPorCodigo(String codigoBarras) async {
    try {
      return await _datasource.obtenerPorCodigo(codigoBarras);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error obteniendo producto por código: $e', s);
    }
  }

  @override
  Future<Producto?> obtenerPorId(int id) async {
    try {
      return await _datasource.obtenerPorId(id);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error obteniendo producto $id: $e', s);
    }
  }
}
