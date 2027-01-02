import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/features/inventory/data/datasources/movimiento_local_datasource.dart';
import 'package:fluxo_go/features/inventory/domain/entities/movimiento_stock.dart';
import 'package:fluxo_go/features/inventory/domain/repositories/movimiento_repository.dart';
import 'package:fluxo_go/licencia/dominio/licencia_guard.dart';

/// Implementación de [MovimientoRepository] sobre [MovimientoLocalDatasource].
class MovimientoRepositoryImpl implements MovimientoRepository {
  final MovimientoLocalDatasource _datasource;

  MovimientoRepositoryImpl(this._datasource);

  @override
  Future<MovimientoStock> registrarEntrada({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
  }) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.registrarEntrada(
        productoId: productoId,
        cantidad: cantidad,
        motivo: motivo,
        usuarioId: usuarioId,
      );
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error registrando entrada: $e', s);
    }
  }

  @override
  Future<MovimientoStock> registrarSalida({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
  }) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.registrarSalida(
        productoId: productoId,
        cantidad: cantidad,
        motivo: motivo,
        usuarioId: usuarioId,
      );
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error registrando salida: $e', s);
    }
  }

  @override
  Future<MovimientoStock> registrarAjuste({
    required int productoId,
    required double nuevoStock,
    required String motivo,
    required int usuarioId,
  }) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.registrarAjuste(
        productoId: productoId,
        nuevoStock: nuevoStock,
        motivo: motivo,
        usuarioId: usuarioId,
      );
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error registrando ajuste: $e', s);
    }
  }

  @override
  Future<MovimientoStock> registrarDevolucion({
    required int productoId,
    required double cantidad,
    required String motivo,
    required int usuarioId,
    int? referenciaId,
  }) async {
    LicenciaGuard.instance.verificarEscritura();
    try {
      return await _datasource.registrarDevolucion(
        productoId: productoId,
        cantidad: cantidad,
        motivo: motivo,
        usuarioId: usuarioId,
        referenciaId: referenciaId,
      );
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error registrando devolución: $e', s);
    }
  }

  @override
  Future<List<MovimientoStock>> historialPorProducto(int productoId) async {
    try {
      return await _datasource.historialPorProducto(productoId);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException(
        'Error obteniendo historial del producto $productoId: $e',
        s,
      );
    }
  }

  @override
  Future<List<MovimientoStock>> listarRecientes({int limite = 50}) async {
    try {
      return await _datasource.listarRecientes(limite: limite);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error listando movimientos: $e', s);
    }
  }
}
