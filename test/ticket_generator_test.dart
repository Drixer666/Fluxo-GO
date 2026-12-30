import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/features/sales/domain/entities/item_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/pago_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/venta.dart';
import 'package:fluxo_go/features/sales/domain/services/ticket_generator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final fecha = DateTime(2026, 12, 30, 18, 30);

  const arroz = ItemVenta(
    productoId: 1,
    nombreSnapshot: 'Arroz',
    precioUnitario: 4.5,
    cantidad: 2,
    subtotal: 9.0,
    descuentoLinea: 0,
  );

  const aceite = ItemVenta(
    productoId: 2,
    nombreSnapshot: 'Aceite',
    precioUnitario: 12.0,
    cantidad: 1,
    subtotal: 12.0,
    descuentoLinea: 0,
  );

  test('ticket al contado incluye folio, ítems, total, vuelto y cajero',
      () {
    final venta = Venta(
      folio: 'V-001',
      tipo: 'venta',
      cajaId: 1,
      usuarioId: 1,
      subtotal: 21.0,
      descuento: 0,
      impuesto: 0,
      total: 21.0,
      metodoPago: 'efectivo',
      montoPagado: 21.0,
      saldoPendiente: 0,
      vuelto: 29.0,
      estado: 'completada',
      sincronizado: false,
      fecha: fecha,
      items: [arroz, aceite],
      pagos: [
        PagoVenta(
          ventaId: 1,
          metodoCodigo: 'efectivo',
          monto: 21.0,
          montoRecibido: 50.0,
          vuelto: 29.0,
          estadoVerificacion: 'verificado',
          fecha: fecha,
        ),
      ],
    );

    final ticket = TicketGenerator.generar(
      venta: venta,
      nombreCajero: 'admin',
      nombreCaja: 'Caja 1',
    );

    expect(ticket, contains('V-001'));
    expect(ticket, contains('Arroz'));
    expect(ticket, contains('Aceite'));
    expect(ticket, contains('TOTAL'));
    expect(ticket, contains('21.00'));
    expect(ticket, contains('29.00')); // vuelto
    expect(ticket, contains('admin'));
    expect(ticket, contains('Caja 1'));
    expect(ticket, contains('Efectivo'));
    expect(ticket, contains('30/12/2026'));
  });

  test('ticket fiado incluye saldo pendiente y etiqueta de crédito', () {
    final venta = Venta(
      folio: 'V-002',
      tipo: 'fiado',
      clienteId: 5,
      cajaId: 1,
      usuarioId: 1,
      subtotal: 15.0,
      descuento: 0,
      impuesto: 0,
      total: 15.0,
      metodoPago: 'fiado',
      montoPagado: 0,
      saldoPendiente: 15.0,
      vuelto: 0,
      estado: 'completada',
      sincronizado: false,
      fecha: fecha,
      items: [arroz],
    );

    final ticket = TicketGenerator.generar(
      venta: venta,
      nombreCliente: 'Juan Pérez',
    );

    expect(ticket, contains('Fiado'));
    expect(ticket, contains('Juan Pérez'));
    expect(ticket, contains('Saldo fiado pendiente'));
    expect(ticket, contains('15.00'));
  });

  test('ticket de venta anulada muestra banner y motivo', () {
    final venta = Venta(
      folio: 'V-004',
      tipo: 'venta',
      cajaId: 1,
      usuarioId: 1,
      subtotal: 9.0,
      descuento: 0,
      impuesto: 0,
      total: 9.0,
      metodoPago: 'efectivo',
      montoPagado: 9.0,
      saldoPendiente: 0,
      vuelto: 0,
      estado: 'anulada',
      sincronizado: false,
      fecha: fecha,
      motivoAnulacion: 'Cobro duplicado',
      fechaAnulacion: fecha.add(const Duration(hours: 2)),
      anuladaPorId: 2,
      items: [arroz],
      pagos: [
        PagoVenta(
          ventaId: 1,
          metodoCodigo: 'efectivo',
          monto: 9.0,
          montoRecibido: 9.0,
          vuelto: 0,
          estadoVerificacion: 'verificado',
          fecha: fecha,
        ),
      ],
    );

    final ticket = TicketGenerator.generar(venta: venta);

    expect(ticket, contains('ANULADA'));
    expect(ticket, contains('Cobro duplicado'));
    expect(ticket, contains('V-004'));
  });

  test('ticket mixto desglosa cada método de pago', () {
    final venta = Venta(
      folio: 'V-003',
      tipo: 'venta',
      cajaId: 1,
      usuarioId: 1,
      subtotal: 20.0,
      descuento: 0,
      impuesto: 0,
      total: 20.0,
      metodoPago: 'mixto',
      montoPagado: 20.0,
      saldoPendiente: 0,
      vuelto: 0,
      estado: 'completada',
      sincronizado: false,
      fecha: fecha,
      items: [aceite],
      pagos: [
        PagoVenta(
          ventaId: 1,
          metodoCodigo: 'efectivo',
          monto: 10.0,
          montoRecibido: 10.0,
          vuelto: 0,
          estadoVerificacion: 'verificado',
          fecha: fecha,
        ),
        PagoVenta(
          ventaId: 1,
          metodoCodigo: 'yape',
          monto: 10.0,
          montoRecibido: 0,
          vuelto: 0,
          estadoVerificacion: 'pendiente',
          fecha: fecha,
        ),
      ],
    );

    final ticket = TicketGenerator.generar(venta: venta);

    expect(ticket, contains('Pago mixto'));
    expect(ticket, contains('Yape'));
    expect(ticket, contains('10.00'));
  });
}
