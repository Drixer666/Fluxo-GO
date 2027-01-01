import 'package:drift/drift.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/sales/domain/entities/item_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/pago_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/venta.dart';
import 'package:fluxo_go/features/sales/domain/repositories/venta_repository.dart';

/// Implementación local (Drift) de acceso a datos de ventas.
///
/// Toda escritura de venta se envuelve en una transacción ACID de Drift:
/// `database.transaction(() async { ... })`.
class VentaLocalDatasource {
  final db.AppDatabase _database;

  VentaLocalDatasource(this._database);

  // =============================================================================
  // REGISTRAR VENTA (transacción ACID)
  // =============================================================================

  /// Registra una venta completa dentro de una transacción de Drift.
  ///
  /// Pasos atómicos:
  /// 1. Valida que la caja esté abierta.
  /// 2. Para cada ítem: descuenta stock en `productos` (permite stock < 0),
  ///    registra `movimientos_stock` y marca `stockNegativo` si queda < 0.
  /// 3. Inserta en `ventas`.
  /// 4. Inserta `items_venta` (con `stockNegativo` calculado).
  /// 5. Inserta `pagos_venta`.
  /// 6. Actualiza `caja.saldo_actual` si el método afecta caja física (efectivo).
  /// 7. Si `tipo == 'fiado'`, inserta/actualiza `fiados_creditos`.
  ///
  /// Lanza [ValidationException] si la caja no está abierta o falta un producto.
  /// Lanza [DatabaseException] si la transacción falla (Drift hace rollback).
  Future<void> registrarVenta(Venta venta) async {
    await _database.transaction(() async {
      // --- 1. Validar caja abierta ---
      final caja = await (_database.select(_database.cajas)
            ..where((t) => t.id.equals(venta.cajaId)))
          .getSingleOrNull();
      if (caja == null) {
        throw DatabaseException('Caja no encontrada: id=${venta.cajaId}');
      }
      if (caja.estado != 'abierta') {
        throw ValidationException(
          'La caja no está abierta (estado: ${caja.estado})',
        );
      }

      // --- 2. Descontar stock y registrar movimientos ---
      final Map<int, bool> stockNegativoPorProducto = {};

      for (final item in venta.items) {
        final producto = await (_database.select(_database.productos)
              ..where((t) => t.id.equals(item.productoId)))
            .getSingleOrNull();
        if (producto == null) {
          throw DatabaseException(
            'Producto no encontrado: id=${item.productoId}',
          );
        }

        final stockAnterior = producto.stockActual;
        final stockNuevo = stockAnterior - item.cantidad;
        final stockNegativo = stockNuevo < 0;
        stockNegativoPorProducto[item.productoId] = stockNegativo;

        await (_database.update(_database.productos)
              ..where((t) => t.id.equals(producto.id)))
            .write(
              db.ProductosCompanion(
                stockActual: Value(stockNuevo),
                updatedAt: Value(DateTime.now()),
                version: Value(producto.version + 1),
              ),
            );

        await _database.into(_database.movimientosStock).insert(
              db.MovimientosStockCompanion(
                productoId: Value(item.productoId),
                tipo: const Value('venta'),
                cantidad: Value(item.cantidad),
                stockAnterior: Value(stockAnterior),
                stockNuevo: Value(stockNuevo),
                motivo: Value('Venta ${venta.folio}'),
                referenciaId: const Value(null),
                usuarioId: Value(venta.usuarioId),
                fecha: Value(DateTime.now()),
              ),
            );
      }

      // --- 3. Insertar venta ---
      // En Drift, .insert() devuelve Future<int> con el id generado.
      final ventaId = await _database.into(_database.ventas).insert(
            db.VentasCompanion(
              folio: Value(venta.folio),
              tipo: Value(venta.tipo),
              clienteId: Value(venta.clienteId),
              cajaId: Value(venta.cajaId),
              usuarioId: Value(venta.usuarioId),
              subtotal: Value(venta.subtotal),
              descuento: Value(venta.descuento),
              impuesto: Value(venta.impuesto),
              total: Value(venta.total),
              metodoPago: Value(venta.metodoPago),
              montoPagado: Value(venta.montoPagado),
              saldoPendiente: Value(venta.saldoPendiente),
              vuelto: Value(venta.vuelto),
              estado: Value(venta.estado),
              sincronizado: const Value(false),
              fecha: Value(venta.fecha),
            ),
          );

      // --- 4. Insertar ítems de venta ---
      for (final item in venta.items) {
        final stockNegativo =
            stockNegativoPorProducto[item.productoId] ?? false;

        await _database.into(_database.itemsVenta).insert(
              db.ItemsVentaCompanion(
                ventaId: Value(ventaId),
                productoId: Value(item.productoId),
                codigoBarrasSnapshot:
                    Value(item.codigoBarrasSnapshot ?? ''),
                nombreSnapshot: Value(item.nombreSnapshot),
                precioUnitario: Value(item.precioUnitario),
                cantidad: Value(item.cantidad),
                subtotal: Value(item.subtotal),
                descuentoLinea: Value(item.descuentoLinea),
                stockNegativo: Value(stockNegativo),
              ),
            );
      }

      // --- 5. Insertar pagos de venta ---
      // Vínculo al medio configurable (Fase 2): se resuelve por código;
      // null si el código no tiene fila (fiado/mixto/históricos).
      final metodosPorCodigo = <String, int>{
        for (final m in await _database.select(_database.metodosPago).get())
          m.codigo: m.id,
      };
      for (final pago in venta.pagos) {
        await _database.into(_database.pagosVenta).insert(
              db.PagosVentaCompanion(
                ventaId: Value(ventaId),
                metodoCodigo: Value(pago.metodoCodigo),
                metodoPagoId: Value(metodosPorCodigo[pago.metodoCodigo]),
                monto: Value(pago.monto),
                montoRecibido: Value(pago.montoRecibido),
                vuelto: Value(pago.vuelto),
                referencia: Value(pago.referencia),
                comprobanteRuta: Value(pago.comprobanteRuta),
                estadoVerificacion: Value(pago.estadoVerificacion),
                fecha: Value(pago.fecha),
              ),
            );
      }

      // --- 6. Actualizar saldo de caja (solo métodos que afectan caja física) ---
      double montoCajaFisica = 0;
      for (final pago in venta.pagos) {
        final metodo = await (_database.select(_database.metodosPago)
              ..where((t) => t.codigo.equals(pago.metodoCodigo)))
            .getSingleOrNull();
        if (metodo != null && metodo.afectaCajaFisica) {
          montoCajaFisica += pago.monto;
        }
      }

      if (montoCajaFisica > 0) {
        await (_database.update(_database.cajas)
              ..where((t) => t.id.equals(caja.id)))
            .write(
              db.CajasCompanion(
                saldoActual: Value(caja.saldoActual + montoCajaFisica),
              ),
            );
      }

      // --- 7. Fiados / créditos ---
      final clienteId = venta.clienteId;
      if (venta.tipo == 'fiado' && clienteId != null) {
        await _database.into(_database.fiadosCreditos).insert(
              db.FiadosCreditosCompanion(
                clienteId: Value(clienteId),
                ventaId: Value(ventaId),
                monto: Value(venta.total),
                montoPagado: Value(venta.montoPagado),
                saldo: Value(venta.saldoPendiente),
                estado: Value(
                  venta.saldoPendiente <= 0 ? 'pagado' : 'pendiente',
                ),
                fechaVencimiento: const Value(null),
                notas: const Value(null),
              ),
            );

        final cliente = await (_database.select(_database.clientes)
              ..where((t) => t.id.equals(clienteId)))
            .getSingleOrNull();
        if (cliente != null) {
          await (_database.update(_database.clientes)
                ..where((t) => t.id.equals(clienteId)))
              .write(
                db.ClientesCompanion(
                  deudaTotal: Value(
                    cliente.deudaTotal + venta.saldoPendiente,
                  ),
                ),
              );
        }
      }
    });
  }

  // =============================================================================
  // CONSULTAS DE LECTURA
  // =============================================================================

  /// Obtiene una venta completa por folio, con ítems y pagos.
  Future<Venta?> obtenerVentaPorFolio(String folio) async {
    final ventaRow = await (_database.select(_database.ventas)
          ..where((t) => t.folio.equals(folio)))
        .getSingleOrNull();
    if (ventaRow == null) return null;

    final items = await (_database.select(_database.itemsVenta)
          ..where((t) => t.ventaId.equals(ventaRow.id)))
        .get();

    final pagos = await (_database.select(_database.pagosVenta)
          ..where((t) => t.ventaId.equals(ventaRow.id)))
        .get();

    return Venta(
      id: ventaRow.id,
      folio: ventaRow.folio,
      tipo: ventaRow.tipo,
      clienteId: ventaRow.clienteId,
      cajaId: ventaRow.cajaId,
      usuarioId: ventaRow.usuarioId,
      subtotal: ventaRow.subtotal,
      descuento: ventaRow.descuento,
      impuesto: ventaRow.impuesto,
      total: ventaRow.total,
      metodoPago: ventaRow.metodoPago,
      montoPagado: ventaRow.montoPagado,
      saldoPendiente: ventaRow.saldoPendiente,
      vuelto: ventaRow.vuelto,
      estado: ventaRow.estado,
      sincronizado: ventaRow.sincronizado,
      fecha: ventaRow.fecha,
      motivoAnulacion: ventaRow.motivoAnulacion,
      fechaAnulacion: ventaRow.fechaAnulacion,
      anuladaPorId: ventaRow.anuladaPorId,
      items: items
          .map((i) => ItemVenta(
                productoId: i.productoId,
                codigoBarrasSnapshot: i.codigoBarrasSnapshot,
                nombreSnapshot: i.nombreSnapshot,
                precioUnitario: i.precioUnitario,
                cantidad: i.cantidad,
                subtotal: i.subtotal,
                descuentoLinea: i.descuentoLinea,
                stockNegativo: i.stockNegativo,
              ))
          .toList(),
      pagos: pagos
          .map((p) => PagoVenta(
                id: p.id,
                ventaId: p.ventaId,
                metodoCodigo: p.metodoCodigo,
                monto: p.monto,
                montoRecibido: p.montoRecibido,
                vuelto: p.vuelto,
                referencia: p.referencia,
                comprobanteRuta: p.comprobanteRuta,
                estadoVerificacion: p.estadoVerificacion,
                fecha: p.fecha,
              ))
          .toList(),
    );
  }

  /// Obtiene solo los ítems de una venta (consulta ligera).
  Future<List<ItemVenta>> obtenerItemsDeVenta(int ventaId) async {
    final rows = await (_database.select(_database.itemsVenta)
          ..where((t) => t.ventaId.equals(ventaId)))
        .get();
    return rows
        .map((i) => ItemVenta(
              productoId: i.productoId,
              codigoBarrasSnapshot: i.codigoBarrasSnapshot,
              nombreSnapshot: i.nombreSnapshot,
              precioUnitario: i.precioUnitario,
              cantidad: i.cantidad,
              subtotal: i.subtotal,
              descuentoLinea: i.descuentoLinea,
              stockNegativo: i.stockNegativo,
            ))
        .toList();
  }

  /// Obtiene solo los pagos de una venta (consulta ligera).
  Future<List<PagoVenta>> obtenerPagosDeVenta(int ventaId) async {
    final rows = await (_database.select(_database.pagosVenta)
          ..where((t) => t.ventaId.equals(ventaId)))
        .get();
    return rows
        .map((p) => PagoVenta(
              id: p.id,
              ventaId: p.ventaId,
              metodoCodigo: p.metodoCodigo,
              monto: p.monto,
              montoRecibido: p.montoRecibido,
              vuelto: p.vuelto,
              referencia: p.referencia,
              comprobanteRuta: p.comprobanteRuta,
              estadoVerificacion: p.estadoVerificacion,
              fecha: p.fecha,
            ))
        .toList();
  }

  /// Listado ligero de ventas resumen sin ítems ni pagos detallados.
  ///
  /// Filtros opcionales por rango de fechas, sincronización, método de
  /// pago y estado. Orden: más recientes primero.
  Future<List<VentaResumen>> listarVentasResumen({
    DateTime? desde,
    DateTime? hasta,
    bool? soloSincronizados,
    String? metodoPago,
    String? estado,
  }) async {
    final query = _database.select(_database.ventas);

    if (desde != null) {
      query.where((t) => t.fecha.isBiggerOrEqualValue(desde));
    }
    if (hasta != null) {
      query.where((t) => t.fecha.isSmallerOrEqualValue(hasta));
    }
    if (soloSincronizados != null) {
      query.where((t) => t.sincronizado.equals(soloSincronizados));
    }
    if (metodoPago != null && metodoPago.isNotEmpty) {
      query.where((t) => t.metodoPago.equals(metodoPago));
    }
    if (estado != null && estado.isNotEmpty) {
      query.where((t) => t.estado.equals(estado));
    }

    final rows = await query.get();
    rows.sort((a, b) => b.fecha.compareTo(a.fecha));

    return rows
        .map((r) => VentaResumen(
              id: r.id,
              folio: r.folio,
              tipo: r.tipo,
              clienteId: r.clienteId,
              cajaId: r.cajaId,
              usuarioId: r.usuarioId,
              total: r.total,
              metodoPago: r.metodoPago,
              montoPagado: r.montoPagado,
              saldoPendiente: r.saldoPendiente,
              vuelto: r.vuelto,
              estado: r.estado,
              sincronizado: r.sincronizado,
              fecha: r.fecha,
            ))
        .toList();
  }

  /// Marca una venta como sincronizada con el servidor remoto.
  Future<void> marcarSincronizada(int ventaId) async {
    await (_database.update(_database.ventas)
          ..where((t) => t.id.equals(ventaId)))
        .write(
          const db.VentasCompanion(
            sincronizado: Value(true),
          ),
        );
  }

  /// Anula una venta de forma atómica, conservando el registro completo.
  ///
  /// Es el espejo inverso de [registrarVenta]:
  /// 1. Valida que la venta exista y esté vigente ('completada').
  /// 2. Devuelve el stock de cada ítem (`stockActual + cantidad`) y
  ///    registra el movimiento inverso `tipo = 'anulacion'`. La reversión
  ///    es aditiva: nunca bloquea por stock negativo (regla de la app).
  /// 3. Marca `ventas.estado = 'anulada'` con motivo, fecha y quién
  ///    (traza histórica; la venta NO se borra).
  /// 4. Resta de `cajas.saldo_actual` el monto de los pagos cuyos métodos
  ///    afectan caja física — solo si ese turno sigue abierto. Un corte
  ///    cerrado es un registro histórico y no se reescribe.
  /// 5. Si era fiado: marca el fiado como 'anulado' con saldo 0 y resta
  ///    la deuda pendiente de `clientes.deudaTotal` (clamp a 0). Los
  ///    abonos ya cobrados no se devuelven automáticamente.
  ///
  /// Lanza [ValidationException] si la venta ya fue anulada o no tiene
  /// sentido la operación; [DatabaseException] si faltan datos.
  Future<void> anularVenta({
    required int ventaId,
    required String motivo,
    required int usuarioId,
  }) async {
    await _database.transaction(() async {
      // --- 1. Venta existe y está vigente ---
      final ventaRow = await (_database.select(_database.ventas)
            ..where((t) => t.id.equals(ventaId)))
          .getSingleOrNull();
      if (ventaRow == null) {
        throw DatabaseException('Venta no encontrada: id=$ventaId');
      }
      if (ventaRow.estado == 'anulada') {
        throw ValidationException(
          'La venta ${ventaRow.folio} ya fue anulada',
        );
      }
      final motivoTexto = motivo.trim();

      // --- 2. Devolver stock y registrar movimiento inverso ---
      final items = await (_database.select(_database.itemsVenta)
            ..where((t) => t.ventaId.equals(ventaId)))
          .get();

      for (final item in items) {
        final producto = await (_database.select(_database.productos)
              ..where((t) => t.id.equals(item.productoId)))
            .getSingleOrNull();
        if (producto == null) {
          throw DatabaseException(
            'Producto no encontrado: id=${item.productoId}',
          );
        }

        final stockAnterior = producto.stockActual;
        final stockNuevo = stockAnterior + item.cantidad;

        await (_database.update(_database.productos)
              ..where((t) => t.id.equals(producto.id)))
            .write(
              db.ProductosCompanion(
                stockActual: Value(stockNuevo),
                updatedAt: Value(DateTime.now()),
                version: Value(producto.version + 1),
              ),
            );

        await _database.into(_database.movimientosStock).insert(
              db.MovimientosStockCompanion(
                productoId: Value(item.productoId),
                tipo: const Value('anulacion'),
                cantidad: Value(item.cantidad),
                stockAnterior: Value(stockAnterior),
                stockNuevo: Value(stockNuevo),
                motivo: Value('Anulación ${ventaRow.folio}: $motivoTexto'),
                referenciaId: Value(ventaId),
                usuarioId: Value(usuarioId),
                fecha: Value(DateTime.now()),
              ),
            );
      }

      // --- 3. Marcar como anulada (nunca borrar) ---
      await (_database.update(_database.ventas)
            ..where((t) => t.id.equals(ventaId)))
          .write(
        db.VentasCompanion(
          estado: const Value('anulada'),
          motivoAnulacion: Value(motivoTexto),
          fechaAnulacion: Value(DateTime.now()),
          anuladaPorId: Value(usuarioId),
        ),
      );

      // --- 4. Revertir caja física (solo turno abierto) ---
      final pagos = await (_database.select(_database.pagosVenta)
            ..where((t) => t.ventaId.equals(ventaId)))
          .get();

      double montoCajaFisica = 0;
      for (final pago in pagos) {
        final metodo = await (_database.select(_database.metodosPago)
              ..where((t) => t.codigo.equals(pago.metodoCodigo)))
            .getSingleOrNull();
        if (metodo != null && metodo.afectaCajaFisica) {
          montoCajaFisica += pago.monto;
        }
      }

      if (montoCajaFisica > 0) {
        final caja = await (_database.select(_database.cajas)
              ..where((t) => t.id.equals(ventaRow.cajaId)))
            .getSingleOrNull();
        if (caja != null && caja.estado == 'abierta') {
          await (_database.update(_database.cajas)
                ..where((t) => t.id.equals(caja.id)))
              .write(
                db.CajasCompanion(
                  saldoActual: Value(caja.saldoActual - montoCajaFisica),
                ),
              );
        }
      }

      // --- 5. Cancelar deuda fiada de esta venta ---
      // Local no nullable: el check en el if compuesto no promueve
      // el campo de la fila (int? -> int en .equals()).
      final clienteIdVenta = ventaRow.clienteId;
      if (ventaRow.tipo == 'fiado' && clienteIdVenta != null) {
        final fiado = await (_database.select(_database.fiadosCreditos)
              ..where((t) => t.ventaId.equals(ventaId)))
            .getSingleOrNull();
        if (fiado != null) {
          final saldoPendiente = fiado.saldo;

          await (_database.update(_database.fiadosCreditos)
                ..where((t) => t.id.equals(fiado.id)))
              .write(
                const db.FiadosCreditosCompanion(
                  estado: Value('anulado'),
                  saldo: Value(0),
                ),
              );

          final cliente = await (_database.select(_database.clientes)
                ..where((t) => t.id.equals(clienteIdVenta)))
              .getSingleOrNull();
          if (cliente != null) {
            final nuevaDeuda = cliente.deudaTotal - saldoPendiente;
            await (_database.update(_database.clientes)
                  ..where((t) => t.id.equals(cliente.id)))
                .write(
                  db.ClientesCompanion(
                    deudaTotal: Value(nuevaDeuda < 0 ? 0 : nuevaDeuda),
                  ),
                );
          }
        }
      }
    });
  }
}
