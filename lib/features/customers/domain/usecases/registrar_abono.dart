import 'package:fluxo_go/core/errors/app_exception.dart';
import '../entities/fiado_credito.dart';
import '../repositories/fiado_repository.dart';

/// Caso de uso: registrar un abono a un fiado.
///
/// Valida monto y método; la actualización atómica del fiado y de la
/// deuda del cliente ocurre en el datasource (transacción Drift).
class RegistrarAbono {
  static const Set<String> metodosPermitidos = {
    'efectivo',
    'yape',
    'plin',
    'tarjeta',
    'transferencia',
  };

  final FiadoRepository _repository;

  RegistrarAbono(this._repository);

  Future<FiadoCredito> call({
    required int fiadoId,
    required double monto,
    required String metodoCodigo,
    String? referencia,
  }) async {
    if (fiadoId <= 0) {
      throw ValidationException('fiadoId debe ser mayor a 0');
    }
    if (monto <= 0) {
      throw ValidationException('El monto del abono debe ser mayor a 0');
    }
    if (!metodosPermitidos.contains(metodoCodigo)) {
      throw ValidationException(
        'Método de abono no soportado: $metodoCodigo',
      );
    }

    final refLimpia = referencia?.trim();
    return _repository.registrarAbono(
      fiadoId: fiadoId,
      monto: monto,
      metodoCodigo: metodoCodigo,
      referencia:
          (refLimpia == null || refLimpia.isEmpty) ? null : refLimpia,
    );
  }
}
