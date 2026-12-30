import 'package:equatable/equatable.dart';
import '../entities/venta.dart';
import '../entities/item_venta.dart';
import '../entities/pago_venta.dart';

/// Resumen ligero de una venta para listados.
///
/// Se usa en consultas de listado donde no se necesitan los ítems ni los
/// pagos detallados, evitando traer datos innecesarios de la base de datos.
class VentaResumen extends Equatable {
  final int id;
  final String folio;
  final String tipo; // 'venta' | 'fiado'
  final int? clienteId;
  final int cajaId;
  final int usuarioId;
  final double total;
  final String metodoPago;
  final double montoPagado;
  final double saldoPendiente;
  final double vuelto;
  final String estado; // 'completada' | 'anulada'
  final bool sincronizado;
  final DateTime fecha;

  const VentaResumen({
    required this.id,
    required this.folio,
    required this.tipo,
    this.clienteId,
    required this.cajaId,
    required this.usuarioId,
    required this.total,
    required this.metodoPago,
    required this.montoPagado,
    required this.saldoPendiente,
    required this.vuelto,
    required this.estado,
    required this.sincronizado,
    required this.fecha,
  });

  @override
  List<Object?> get props => [
        id,
        folio,
        tipo,
        clienteId,
        cajaId,
        usuarioId,
        total,
        metodoPago,
        montoPagado,
        saldoPendiente,
        vuelto,
        estado,
        sincronizado,
        fecha,
      ];
}

/// Contrato de persistencia y consulta de ventas (capa domain).
///
/// No depende de Flutter ni Drift. Su implementación reside en la capa data.
abstract class VentaRepository {
  /// Registra una venta completa en una transacción ACID.
  ///
  /// Reglas de negocio que debe aplicar la implementación (y el caso de uso):
  /// - Si [tipo] == 'fiado', [clienteId] no debe ser nulo (obligatorio en fiados).
  /// - La suma de pagos debe ser coherente con [montoPagado].
  /// - [vuelto] es la suma de vueltos reales por línea de efectivo.
  /// - El stock negativo se permite (no bloquea), se marca por ítem.
  Future<void> registrarVenta(Venta venta);

  /// Obtiene una venta completa con sus ítems y pagos detallados.
  Future<Venta?> obtenerVentaPorFolio(String folio);

  /// Obtiene solo los ítems de una venta (consulta ligera separada de pagos).
  Future<List<ItemVenta>> obtenerItemsDeVenta(int ventaId);

  /// Obtiene solo los pagos de una venta (consulta ligera separada de ítems).
  Future<List<PagoVenta>> obtenerPagosDeVenta(int ventaId);

  /// Listado ligero de ventas sin ítems ni pagos detallados.
  ///
  /// Filtros opcionales por rango de fechas, estado de sincronización,
  /// método de pago y estado de la venta ('completada' | 'anulada').
  Future<List<VentaResumen>> listarVentasResumen({
    DateTime? desde,
    DateTime? hasta,
    bool? soloSincronizados,
    String? metodoPago,
    String? estado,
  });

  /// Marca una venta como sincronizada con el servidor remoto.
  Future<void> marcarSincronizada(int ventaId);

  /// Anula una venta de forma atómica, conservando el registro:
  /// - marca `ventas.estado = 'anulada'` con motivo, fecha y quién;
  /// - devuelve el stock de cada ítem y registra el movimiento inverso;
  /// - resta de la caja el monto de los métodos que la afectan
  ///   (solo si el turno sigue abierto; un corte cerrado es histórico);
  /// - cancela la deuda pendiente en `fiados_creditos` y `clientes`.
  ///
  /// Lanza [ValidationException] si la venta no existe o ya fue anulada.
  Future<void> anularVenta({
    required int ventaId,
    required String motivo,
    required int usuarioId,
  });
}
