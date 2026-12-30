import '../entities/corte_caja.dart';
import '../entities/turno_caja.dart';

/// Contrato de persistencia de turnos y cortes de caja.
///
/// No depende de Flutter ni Drift. Su implementación reside en la capa data
/// y ejecuta apertura/cierre en transacciones según corresponda.
abstract class CajaRepository {
  /// Turno actualmente abierto, si existe.
  Future<TurnoCaja?> obtenerActiva();

  /// Abre un turno nuevo. Falla si ya hay uno abierto.
  Future<TurnoCaja> abrir({
    required String nombre,
    required int usuarioId,
    required double saldoInicial,
  });

  /// Cierra el turno indicado por id, genera su corte con el desglose
  /// por método (desde `pagos_venta` de ese turno) y devuelve el corte.
  ///
  /// `saldoEsperado = saldoInicial + totalEfectivo`;
  /// `diferencia = saldoReal - saldoEsperado`;
  /// estado `cuadrado` si la diferencia es 0, si no `desajustado`.
  Future<CorteCaja> cerrar({
    required int turnoId,
    required double saldoReal,
  });

  /// Turnos (abiertos y cerrados), del más reciente al más antiguo.
  Future<List<TurnoCaja>> listarTurnos();

  /// Cortes registrados, del más reciente al más antiguo.
  Future<List<CorteCaja>> listarCortes();
}
