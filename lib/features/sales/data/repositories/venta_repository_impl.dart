import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/features/sales/data/datasources/venta_local_datasource.dart';
import 'package:fluxo_go/features/sales/domain/entities/item_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/pago_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/venta.dart';
import 'package:fluxo_go/features/sales/domain/repositories/venta_repository.dart';

/// Implementación de [VentaRepository] sobre [VentaLocalDatasource].
///
/// Capa data: puede importar Drift y Flutter si fuera necesario, pero esta
/// implementación delega toda la persistencia al datasource local, que ya
/// maneja las tablas de Drift dentro de transacciones ACID.
class VentaRepositoryImpl implements VentaRepository {
  final VentaLocalDatasource _datasource;

  VentaRepositoryImpl(this._datasource);

  @override
  Future<void> registrarVenta(Venta venta) async {
    try {
      await _datasource.registrarVenta(venta);
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error registrando venta: $e', s);
    }
  }

  @override
  Future<Venta?> obtenerVentaPorFolio(String folio) async {
    try {
      return _datasource.obtenerVentaPorFolio(folio);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error obteniendo venta por folio: $e', s);
    }
  }

  @override
  Future<List<ItemVenta>> obtenerItemsDeVenta(int ventaId) async {
    try {
      return _datasource.obtenerItemsDeVenta(ventaId);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException(
        'Error obteniendo ítems de venta $ventaId: $e',
        s,
      );
    }
  }

  @override
  Future<List<PagoVenta>> obtenerPagosDeVenta(int ventaId) async {
    try {
      return _datasource.obtenerPagosDeVenta(ventaId);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException(
        'Error obteniendo pagos de venta $ventaId: $e',
        s,
      );
    }
  }

  @override
  Future<List<VentaResumen>> listarVentasResumen({
    DateTime? desde,
    DateTime? hasta,
    bool? soloSincronizados,
  }) async {
    try {
      return _datasource.listarVentasResumen(
        desde: desde,
        hasta: hasta,
        soloSincronizados: soloSincronizados,
      );
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException(
        'Error listando ventas resumen: $e',
        s,
      );
    }
  }

  @override
  Future<void> marcarSincronizada(int ventaId) async {
    try {
      await _datasource.marcarSincronizada(ventaId);
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException(
        'Error marcando venta $ventaId como sincronizada: $e',
        s,
      );
    }
  }

  @override
  Future<void> anularVenta(int ventaId) async {
    // Bloqueado intencionalmente: sin reversión atómica de stock, caja y
    // fiado no es seguro permitir anulación. Implementar cuando el datasource
    // tenga la reversión dentro de una transacción de Drift.
    throw DatabaseException(
      'anularVenta bloqueado: reversión atómica no implementada (ventaId=$ventaId)',
    );
  }
}


