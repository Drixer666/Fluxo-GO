import 'package:fluxo_go/core/errors/app_exception.dart';
import '../entities/venta.dart';
import '../repositories/venta_repository.dart';

/// Caso de uso: registrar una venta completa en una transacción ACID.
///
/// Flujo de la implementación (capa data):
/// 1. Validar reglas de negocio (ver asserts/domain checks abajo).
/// 2. Abrir transacción en Drift: `database.transaction((tx) async {...})`.
/// 3. Descontar stock en `productos` (permitir stock < 0, marcar `stockNegativo` en el ítem).
/// 4. Insertar en `ventas`.
/// 5. Insertar `items_venta`.
/// 6. Insertar `pagos_venta`.
/// 7. Insertar `movimientos_stock` (uno por producto afectado).
/// 8. Si tipo == 'fiado', insertar/actualizar `fiados_creditos`.
/// 9. Ajustar `caja.saldo_actual` si el método afecta caja física (efectivo).
/// 10. Commit.
///
/// Reglas de negocio validadas aquí (capa domain, sin Flutter ni Drift):
/// - Si `venta.tipo == 'fiado'` y `venta.montoPagado == 0` (fiado 100%),
///   `venta.pagos` debe estar vacía (sin línea de pago 'fiado').
/// - Si `venta.tipo == 'fiado'` y `venta.montoPagado > 0` (fiado parcial),
///   `venta.pagos` no debe estar vacía.
/// - `venta.clienteId` es obligatorio cuando `venta.tipo == 'fiado'`.
/// - `venta.total > 0`.
/// - `venta.montoPagado >= 0` y `venta.saldoPendiente >= 0`.
/// - `venta.montoPagado + venta.saldoPendiente == venta.total`.
/// - Si `venta.pagos.length > 1`, `venta.metodoPago` debe ser 'mixto'.
/// - Suma de `venta.pagos[].monto` debe ser coherente con `venta.montoPagado`
///   (tolerancia de punto flotante: diferencia <= 0.01).
/// - Cada pago: `monto >= 0`, `montoRecibido >= 0`, `vuelto >= 0`.
/// - Vuelto por línea de efectivo: si `pago.metodoCodigo == 'efectivo'`,
///   `pago.vuelto == pago.montoRecibido - pago.monto` cuando `montoRecibido > 0`;
///   si `montoRecibido == 0`, `vuelto == 0`.
/// - Cada ítem: `cantidad > 0`, `precioUnitario >= 0`.
/// - El stock negativo se permite; no bloquea el cobro. Se marca `stockNegativo = true`
///   en el ítem correspondiente para alerta visual + sonora en UI.
///
/// Retorna el `folio` de la venta registrada.
class RegistrarVenta {
  final VentaRepository _repository;

  RegistrarVenta(this._repository);

  /// Ejecuta el registro de la venta.
  ///
  /// Lanza [ValidationException] si alguna regla de negocio falla.
  /// Lanza [DatabaseException] si la transacción falla.
  Future<String> call(Venta venta) async {
    _validarVenta(venta);
    _validarPagos(venta);
    _validarItems(venta);

    // Delegar al repositorio, que ejecuta la transacción ACID en Drift.
    // El folio ya viene en la entidad; si el repositorio lo genera, se actualiza.
    await _repository.registrarVenta(venta);

    return venta.folio;
  }

  void _validarVenta(Venta venta) {
    if (venta.folio.isEmpty) {
      throw ValidationException('El folio de la venta es obligatorio');
    }

    if (venta.tipo != 'venta' && venta.tipo != 'fiado') {
      throw ValidationException("tipo debe ser 'venta' o 'fiado'");
    }

    // Regla obligatoria: clienteId requerido en fiados
    if (venta.tipo == 'fiado' && venta.clienteId == null) {
      throw ValidationException(
        'clienteId es obligatorio cuando tipo es fiado',
      );
    }

    // Fiado 100%: lista de pagos vacía (sin línea de pago 'fiado')
    if (venta.tipo == 'fiado' && venta.montoPagado == 0) {
      if (venta.pagos.isNotEmpty) {
        throw ValidationException(
          'fiado 100% no debe tener pagos registrados (montoPagado == 0)',
        );
      }
    }

    // Fiado parcial: debe haber al menos un pago
    if (venta.tipo == 'fiado' && venta.montoPagado > 0) {
      if (venta.pagos.isEmpty) {
        throw ValidationException(
          'fiado parcial requiere al menos un pago registrado',
        );
      }
    }

    // Más de un pago requiere metodoPago == 'mixto'
    if (venta.pagos.length > 1 && venta.metodoPago != 'mixto') {
      throw ValidationException(
        'cuando hay más de un pago, metodoPago debe ser "mixto" '
        '(actual: ${venta.metodoPago})',
      );
    }

    if (venta.cajaId <= 0) {
      throw ValidationException('cajaId debe ser mayor a 0');
    }

    if (venta.usuarioId <= 0) {
      throw ValidationException('usuarioId debe ser mayor a 0');
    }

    if (venta.total <= 0) {
      throw ValidationException('total debe ser mayor a 0');
    }

    if (venta.montoPagado < 0) {
      throw ValidationException('montoPagado no puede ser negativo');
    }

    if (venta.saldoPendiente < 0) {
      throw ValidationException('saldoPendiente no puede ser negativo');
    }

    // Consistencia: montoPagado + saldoPendiente == total
    final diferenciaTotal = (venta.montoPagado + venta.saldoPendiente -
            venta.total)
        .abs();
    if (diferenciaTotal > 0.01) {
      throw ValidationException(
        'montoPagado + saldoPendiente debe ser igual a total '
        '(diferencia: $diferenciaTotal)',
      );
    }

    // El vuelto de la venta debe ser >= 0
    if (venta.vuelto < 0) {
      throw ValidationException('vuelto no puede ser negativo');
    }

    if (venta.items.isEmpty) {
      throw ValidationException('la venta debe tener al menos un ítem');
    }
  }

  void _validarPagos(Venta venta) {
    // Fiado 100%: sin pagos (validado ya en _validarVenta).
    if (venta.tipo == 'fiado' && venta.montoPagado == 0) {
      return;
    }

    if (venta.pagos.isEmpty) {
      throw ValidationException('la venta debe tener al menos un pago');
    }

    double sumaPagos = 0;
    for (final pago in venta.pagos) {
      if (pago.monto < 0) {
        throw ValidationException(
          'el monto del pago no puede ser negativo (método: ${pago.metodoCodigo})',
        );
      }
      if (pago.montoRecibido < 0) {
        throw ValidationException(
          'montoRecibido no puede ser negativo (método: ${pago.metodoCodigo})',
        );
      }
      if (pago.vuelto < 0) {
        throw ValidationException(
          'vuelto no puede ser negativo (método: ${pago.metodoCodigo})',
        );
      }

      // Vuelto por línea de efectivo
      if (pago.metodoCodigo == 'efectivo') {
        final vueltoEsperado = pago.montoRecibido > 0
            ? pago.montoRecibido - pago.monto
            : 0.0;
        final diferenciaVuelto = (pago.vuelto - vueltoEsperado).abs();
        if (diferenciaVuelto > 0.01) {
          throw ValidationException(
            'vuelto por línea de efectivo inconsistente: '
            'vuelto=${pago.vuelto}, esperado=$vueltoEsperado '
            '(montoRecibido=${pago.montoRecibido}, monto=${pago.monto})',
          );
        }
      }

      sumaPagos += pago.monto;
    }

    // Consistencia: suma de pagos == montoPagado (tolerancia 0.01)
    final diferenciaPagos = (sumaPagos - venta.montoPagado).abs();
    if (diferenciaPagos > 0.01) {
      throw ValidationException(
        'la suma de pagos ($sumaPagos) debe coincidir con montoPagado '
        '(${venta.montoPagado}) (diferencia: $diferenciaPagos)',
      );
    }
  }

  void _validarItems(Venta venta) {
    for (final item in venta.items) {
      if (item.cantidad <= 0) {
        throw ValidationException(
          'cantidad debe ser mayor a 0 (producto: ${item.productoId})',
        );
      }
      if (item.precioUnitario < 0) {
        throw ValidationException(
          'precioUnitario no puede ser negativo (producto: ${item.productoId})',
        );
      }
      if (item.subtotal < 0) {
        throw ValidationException(
          'subtotal no puede ser negativo (producto: ${item.productoId})',
        );
      }
      // stockNegativo se permite: no hay validación que bloquee aquí.
    }
  }
}
