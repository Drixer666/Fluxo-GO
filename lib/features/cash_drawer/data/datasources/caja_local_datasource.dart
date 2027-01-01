import 'package:drift/drift.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/cash_drawer/domain/entities/corte_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/turno_caja.dart';

/// Implementación local (Drift) de turnos y cortes de caja.
class CajaLocalDatasource {
  final db.AppDatabase _database;

  CajaLocalDatasource(this._database);

  /// Turno abierto actualmente, si existe.
  Future<TurnoCaja?> obtenerActiva() async {
    final row = await (_database.select(_database.cajas)
          ..where((t) => t.estado.equals('abierta')))
        .getSingleOrNull();
    return row == null ? null : _toTurno(row);
  }

  /// Abre un turno nuevo. Falla si ya hay uno abierto.
  Future<TurnoCaja> abrir({
    required String nombre,
    required int usuarioId,
    required double saldoInicial,
  }) async {
    final activa = await obtenerActiva();
    if (activa != null) {
      throw ValidationException(
        'Ya hay una caja abierta: ${activa.nombre} (id ${activa.id})',
      );
    }

    final ahora = DateTime.now();
    final id = await _database.into(_database.cajas).insert(
          db.CajasCompanion(
            nombre: Value(nombre),
            estado: const Value('abierta'),
            saldoInicial: Value(saldoInicial),
            saldoActual: Value(saldoInicial),
            usuarioId: Value(usuarioId),
            fechaApertura: Value(ahora),
          ),
        );

    final row =
        await (_database.select(_database.cajas)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    if (row == null) {
      throw DatabaseException('No se pudo obtener el turno creado');
    }
    return _toTurno(row);
  }

  /// Cierra el turno en una transacción: marca la caja como cerrada y
  /// registra el corte con el desglose por método de pago del turno.
  ///
  /// Totales por método: suma de `pagos_venta.monto` agrupada por
  /// `metodo_codigo` de las ventas de este turno. `totalMixto` es la
  /// suma de las líneas pertenecientes a ventas mixtas (informativo,
  /// se solapa con los totales por método).
  /// `saldoEsperado = saldoInicial + totalEfectivo`.
  Future<CorteCaja> cerrar({
    required int turnoId,
    required double saldoReal,
  }) async {
    late CorteCaja corte;
    await _database.transaction(() async {
      final turnoRow =
          await (_database.select(_database.cajas)
                ..where((t) => t.id.equals(turnoId)))
              .getSingleOrNull();
      if (turnoRow == null) {
        throw DatabaseException('Turno de caja no encontrado: id=$turnoId');
      }
      if (turnoRow.estado != 'abierta') {
        throw ValidationException(
          'El turno ya está cerrado (estado: ${turnoRow.estado})',
        );
      }

      final ventas = await (_database.select(_database.ventas)
            ..where((t) => t.cajaId.equals(turnoId)))
          .get();
      final ventaIds = ventas.map((v) => v.id).toList();
      final pagos = ventaIds.isEmpty
          ? const []
          : await (_database.select(_database.pagosVenta)
                ..where((t) => t.ventaId.isIn(ventaIds)))
              .get();

      final totales = <String, double>{};
      for (final pago in pagos) {
        totales.update(
          pago.metodoCodigo,
          (acc) => acc + pago.monto,
          ifAbsent: () => pago.monto,
        );
      }
      final idsMixtos =
          ventas.where((v) => v.metodoPago == 'mixto').map((v) => v.id).toSet();
      final totalMixto = CurrencyUtils.round2(
        pagos
            .where((p) => idsMixtos.contains(p.ventaId))
            .fold<double>(0, (acc, p) => acc + p.monto),
      );
      double totalDe(String codigo) =>
          CurrencyUtils.round2(totales[codigo] ?? 0);

      final totalEfectivo = totalDe('efectivo');

      // Egresos pagados en efectivo del turno (Fase 2): restan del
      // efectivo esperado y se reportan aparte del total de ventas.
      final gastosTurno = await (_database.select(_database.gastosCaja)
            ..where((t) => t.turnoCajaId.equals(turnoId)))
          .get();
      final metodosRows = await _database.select(_database.metodosPago).get();
      final idsEfectivo = <int>{
        for (final m in metodosRows)
          if (m.codigo == 'efectivo' || m.grupo == 'efectivo') m.id,
      };
      final egresosEfectivo = CurrencyUtils.round2(
        gastosTurno
            .where((g) => idsEfectivo.contains(g.metodoPagoId))
            .fold<double>(0, (acc, g) => acc + g.monto),
      );
      final saldoEsperado = CurrencyUtils.round2(
        turnoRow.saldoInicial + totalEfectivo - egresosEfectivo,
      );
      final diferencia = CurrencyUtils.round2(saldoReal - saldoEsperado);
      final ahora = DateTime.now();

      await (_database.update(_database.cajas)
            ..where((t) => t.id.equals(turnoId)))
          .write(
        db.CajasCompanion(
          estado: const Value('cerrada'),
          saldoActual: Value(saldoReal),
          fechaCierre: Value(ahora),
        ),
      );

      final corteId = await _database.into(_database.corteCaja).insert(
            db.CorteCajaCompanion(
              cajaId: Value(turnoId),
              fecha: Value(ahora),
              totalEfectivo: Value(totalEfectivo),
              totalYape: Value(totalDe('yape')),
              totalPlin: Value(totalDe('plin')),
              totalTarjeta: Value(totalDe('tarjeta')),
              totalTransferencia: Value(totalDe('transferencia')),
              totalFiado: Value(totalDe('fiado')),
              totalMixto: Value(totalMixto),
              saldoEsperado: Value(saldoEsperado),
              saldoReal: Value(saldoReal),
              diferencia: Value(diferencia),
              estado: Value(diferencia == 0 ? 'cuadrado' : 'desajustado'),
              usuarioId: Value(turnoRow.usuarioId),
            ),
          );

      final corteRow =
          await (_database.select(_database.corteCaja)
                ..where((t) => t.id.equals(corteId)))
              .getSingleOrNull();
      if (corteRow == null) {
        throw DatabaseException('No se pudo obtener el corte generado');
      }
      corte = _toCorte(corteRow, totalEgresosEfectivo: egresosEfectivo);
    });
    return corte;
  }

  /// Desglose exacto por medio de pago del turno (suma de
  /// `pagos_venta.monto` por código; misma convención que el corte).
  Future<Map<String, double>> desglosePorMetodo(int turnoId) async {
    final ventas = await (_database.select(_database.ventas)
          ..where((t) => t.cajaId.equals(turnoId)))
        .get();
    if (ventas.isEmpty) return const {};
    final ventaIds = ventas.map((v) => v.id).toList();
    final pagos = await (_database.select(_database.pagosVenta)
          ..where((t) => t.ventaId.isIn(ventaIds)))
        .get();
    final totales = <String, double>{};
    for (final pago in pagos) {
      totales.update(
        pago.metodoCodigo,
        (acc) => acc + pago.monto,
        ifAbsent: () => pago.monto,
      );
    }
    return {
      for (final e in totales.entries) e.key: CurrencyUtils.round2(e.value),
    };
  }

  /// Turnos del más reciente al más antiguo.
  Future<List<TurnoCaja>> listarTurnos() async {
    final rows = await _database.select(_database.cajas).get();
    final turnos = rows.map(_toTurno).toList();
    turnos.sort(
      (a, b) => (b.fechaApertura ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(a.fechaApertura ?? DateTime.fromMillisecondsSinceEpoch(0)),
    );
    return turnos;
  }

  /// Cortes del más reciente al más antiguo.
  Future<List<CorteCaja>> listarCortes() async {
    final rows = await _database.select(_database.corteCaja).get();
    final cortes = rows.map(_toCorte).toList();
    cortes.sort((a, b) => b.fecha.compareTo(a.fecha));
    return cortes;
  }

  TurnoCaja _toTurno(db.Caja row) {
    return TurnoCaja(
      id: row.id,
      nombre: row.nombre,
      estado: row.estado,
      saldoInicial: row.saldoInicial,
      saldoActual: row.saldoActual,
      usuarioId: row.usuarioId,
      fechaApertura: row.fechaApertura,
      fechaCierre: row.fechaCierre,
    );
  }

  CorteCaja _toCorte(db.CorteCajaData row, {double totalEgresosEfectivo = 0}) {
    return CorteCaja(
      id: row.id,
      cajaId: row.cajaId,
      fecha: row.fecha,
      totalEgresosEfectivo: totalEgresosEfectivo,
      totalEfectivo: row.totalEfectivo,
      totalYape: row.totalYape,
      totalPlin: row.totalPlin,
      totalTarjeta: row.totalTarjeta,
      totalTransferencia: row.totalTransferencia,
      totalFiado: row.totalFiado,
      totalMixto: row.totalMixto,
      saldoEsperado: row.saldoEsperado,
      saldoReal: row.saldoReal,
      diferencia: row.diferencia,
      estado: row.estado,
      usuarioId: row.usuarioId,
    );
  }
}
