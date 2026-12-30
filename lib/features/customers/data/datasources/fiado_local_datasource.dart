import 'package:drift/drift.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/customers/domain/entities/fiado_credito.dart';

/// Implementación local (Drift) de fiados y abonos.
class FiadoLocalDatasource {
  final db.AppDatabase _database;

  FiadoLocalDatasource(this._database);

  /// Lista fiados con filtros opcionales por cliente y/o estado.
  Future<List<FiadoCredito>> listar({int? clienteId, String? estado}) async {
    final query = _database.select(_database.fiadosCreditos);
    if (clienteId != null) {
      query.where((t) => t.clienteId.equals(clienteId));
    }
    if (estado != null && estado.isNotEmpty) {
      query.where((t) => t.estado.equals(estado));
    }
    final rows = await query.get();
    return rows.map(_toEntity).toList();
  }

  /// Fiado por id, si existe.
  Future<FiadoCredito?> obtenerPorId(int id) async {
    final row = await (_database.select(_database.fiadosCreditos)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toEntity(row);
  }

  /// Registra un abono en una transacción ACID:
  /// actualiza `fiados_creditos` (montoPagado/saldo/estado) y reduce
  /// `clientes.deudaTotal` en el mismo monto.
  ///
  /// Nota: el esquema v1 no tiene tabla de libro de abonos; el abono
  /// queda reflejado en los saldos. `metodoCodigo`/`referencia` viajan
  /// en la API para un futuro ledger sin romper el contrato.
  Future<FiadoCredito> registrarAbono({
    required int fiadoId,
    required double monto,
    required String metodoCodigo,
    String? referencia,
  }) async {
    late FiadoCredito actualizado;
    await _database.transaction(() async {
      final row = await (_database.select(_database.fiadosCreditos)
            ..where((t) => t.id.equals(fiadoId)))
          .getSingleOrNull();
      if (row == null) {
        throw DatabaseException('Fiado no encontrado: id=$fiadoId');
      }
      if (row.estado == 'pagado' || row.estado == 'anulado') {
        throw ValidationException(
          'Este fiado ya está ${row.estado} y no admite abonos',
        );
      }

      final montoRedondeado = CurrencyUtils.round2(monto);
      final saldoActual = CurrencyUtils.round2(row.saldo);
      if (montoRedondeado > saldoActual) {
        throw ValidationException(
          'El abono ${CurrencyUtils.format(montoRedondeado)} supera el '
          'saldo pendiente ${CurrencyUtils.format(saldoActual)}',
        );
      }

      final nuevoPagado =
          CurrencyUtils.round2(row.montoPagado + montoRedondeado);
      var nuevoSaldo = CurrencyUtils.round2(row.saldo - montoRedondeado);
      if (nuevoSaldo < 0) nuevoSaldo = 0;
      final nuevoEstado = nuevoSaldo <= 0 ? 'pagado' : 'parcial';

      await (_database.update(_database.fiadosCreditos)
            ..where((t) => t.id.equals(fiadoId)))
          .write(
        db.FiadosCreditosCompanion(
          montoPagado: Value(nuevoPagado),
          saldo: Value(nuevoSaldo),
          estado: Value(nuevoEstado),
        ),
      );

      final clienteRow =
          await (_database.select(_database.clientes)
                ..where((t) => t.id.equals(row.clienteId)))
              .getSingleOrNull();
      if (clienteRow == null) {
        throw DatabaseException(
          'Cliente del fiado no encontrado: id=${row.clienteId}',
        );
      }
      final nuevaDeuda = CurrencyUtils.round2(
        clienteRow.deudaTotal - montoRedondeado,
      );
      await (_database.update(_database.clientes)
            ..where((t) => t.id.equals(row.clienteId)))
          .write(
        db.ClientesCompanion(
          deudaTotal: Value(nuevaDeuda < 0 ? 0 : nuevaDeuda),
        ),
      );

      actualizado = FiadoCredito(
        id: row.id,
        clienteId: row.clienteId,
        ventaId: row.ventaId,
        monto: row.monto,
        montoPagado: nuevoPagado,
        saldo: nuevoSaldo,
        estado: nuevoEstado,
        fechaVencimiento: row.fechaVencimiento,
        notas: row.notas,
      );
    });
    return actualizado;
  }

  FiadoCredito _toEntity(db.FiadosCredito row) {
    return FiadoCredito(
      id: row.id,
      clienteId: row.clienteId,
      ventaId: row.ventaId,
      monto: row.monto,
      montoPagado: row.montoPagado,
      saldo: row.saldo,
      estado: row.estado,
      fechaVencimiento: row.fechaVencimiento,
      notas: row.notas,
    );
  }
}
