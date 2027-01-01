import 'package:drift/drift.dart';

import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/cash_drawer/domain/entities/gasto_caja.dart';

/// Egresos de caja sobre Drift (Fase 2). Los triggers de la `sync_queue`
/// encolan cada cambio solos.
class GastoLocalDatasource {
  GastoLocalDatasource(this._database);

  final db.AppDatabase _database;

  /// Categorías de egreso (valores persistidos).
  static const List<String> categorias = [
    'proveedor',
    'pasaje',
    'servicio',
    'retiro_dueno',
    'otro',
  ];

  /// Etiqueta legible de una categoría.
  static String etiquetaCategoria(String categoria) {
    switch (categoria) {
      case 'proveedor':
        return 'Proveedor';
      case 'pasaje':
        return 'Pasaje';
      case 'servicio':
        return 'Servicio';
      case 'retiro_dueno':
        return 'Retiro del dueño';
      default:
        return 'Otro';
    }
  }

  Future<GastoCaja> registrar({
    required int turnoCajaId,
    required double monto,
    required String concepto,
    required String categoria,
    int? metodoPagoId,
  }) async {
    final conceptoLimpio = concepto.trim();
    if (conceptoLimpio.isEmpty) {
      throw ValidationException('Escribe el concepto del egreso.');
    }
    if (monto <= 0) {
      throw ValidationException('El monto del egreso debe ser mayor a 0.');
    }
    final id = await _database
        .into(_database.gastosCaja)
        .insert(
          db.GastosCajaCompanion(
            turnoCajaId: Value(turnoCajaId),
            monto: Value(CurrencyUtils.round2(monto)),
            concepto: Value(conceptoLimpio),
            categoria: Value(
              categorias.contains(categoria) ? categoria : 'otro',
            ),
            metodoPagoId: Value(metodoPagoId),
          ),
        );
    final row = await (_database.select(
      _database.gastosCaja,
    )..where((t) => t.id.equals(id))).getSingle();
    return _toEntity(row);
  }

  /// Edita un egreso (solo antes del cierre del turno; lo valida la UI).
  Future<void> actualizar(
    int id, {
    required double monto,
    required String concepto,
    required String categoria,
    int? metodoPagoId,
  }) async {
    final conceptoLimpio = concepto.trim();
    if (conceptoLimpio.isEmpty) {
      throw ValidationException('Escribe el concepto del egreso.');
    }
    if (monto <= 0) {
      throw ValidationException('El monto del egreso debe ser mayor a 0.');
    }
    await (_database.update(
      _database.gastosCaja,
    )..where((t) => t.id.equals(id))).write(
      db.GastosCajaCompanion(
        monto: Value(CurrencyUtils.round2(monto)),
        concepto: Value(conceptoLimpio),
        categoria: Value(categorias.contains(categoria) ? categoria : 'otro'),
        metodoPagoId: Value(metodoPagoId),
      ),
    );
  }

  /// Anula un egreso (borrado local; el trigger encola el tombstone remoto).
  Future<void> eliminar(int id) async {
    await (_database.delete(
      _database.gastosCaja,
    )..where((t) => t.id.equals(id))).go();
  }

  /// Egresos del turno, del más reciente al más antiguo.
  Future<List<GastoCaja>> listarPorTurno(int turnoCajaId) async {
    final rows =
        await (_database.select(_database.gastosCaja)
              ..where(
                (t) => t.turnoCajaId.equals(turnoCajaId) & t.deletedAt.isNull(),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.fecha)]))
            .get();
    return rows.map(_toEntity).toList();
  }

  /// Total de egresos del turno pagados en efectivo (grupo/código
  /// efectivo): es lo que resta del efectivo esperado en el corte.
  Future<double> totalEfectivoPorTurno(int turnoCajaId) async {
    final gastos = await listarPorTurno(turnoCajaId);
    if (gastos.isEmpty) return 0;
    final metodos = await _database.select(_database.metodosPago).get();
    final esEfectivo = <int>{
      for (final m in metodos)
        if (m.codigo == 'efectivo' || m.grupo == 'efectivo') m.id,
    };
    var total = 0.0;
    for (final g in gastos) {
      if (g.metodoPagoId != null && esEfectivo.contains(g.metodoPagoId)) {
        total += g.monto;
      }
    }
    return CurrencyUtils.round2(total);
  }

  /// Total de egresos del turno (todos los medios).
  Future<double> totalPorTurno(int turnoCajaId) async {
    final gastos = await listarPorTurno(turnoCajaId);
    return CurrencyUtils.round2(
      gastos.fold<double>(0, (acc, g) => acc + g.monto),
    );
  }

  GastoCaja _toEntity(db.GastosCajaData row) {
    return GastoCaja(
      id: row.id,
      turnoCajaId: row.turnoCajaId,
      monto: row.monto,
      concepto: row.concepto,
      categoria: row.categoria,
      metodoPagoId: row.metodoPagoId,
      fecha: row.fecha,
    );
  }
}
