import '../entities/fiado_credito.dart';

/// Contrato de créditos/fiado y abonos. Sin Flutter ni Drift.
abstract class FiadoRepository {
  /// Lista fiados con filtros opcionales por cliente y/o estado
  /// (`pendiente`/`parcial`/`pagado`/`anulado`).
  Future<List<FiadoCredito>> listar({int? clienteId, String? estado});

  /// Fiado por id, si existe.
  Future<FiadoCredito?> obtenerPorId(int id);

  /// Registra un abono en una transacción: actualiza el fiado
  /// (montoPagado/saldo/estado) y la deuda del cliente.
  ///
  /// Rechaza abonos sobre fiados pagados/anulados y montos que
  /// superan el saldo pendiente.
  Future<FiadoCredito> registrarAbono({
    required int fiadoId,
    required double monto,
    required String metodoCodigo,
    String? referencia,
  });
}
