import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() {
    container.dispose();
  });

  PosCartNotifier notifier() => container.read(posCartProvider.notifier);

  void agregarLineaBase() {
    notifier().addLine(
      const CartLine(
        productoId: 1,
        nombre: 'Inca Kola 500ml',
        precioUnitario: 10,
        cantidad: 2,
      ),
    );
  }

  group('PosCartNotifier.buildVenta', () {
    test('efectivo: vuelto por línea y pago completo', () {
      agregarLineaBase();
      notifier().setMontoRecibidoEfectivo(50);

      final venta = notifier().buildVenta(cajaId: 1, usuarioId: 1);

      // Los precios incluyen impuestos (Paso 19): total = subtotal.
      // Recibido 50 → vuelto 30.
      expect(venta.total, closeTo(20.0, 0.001));
      expect(venta.montoPagado, closeTo(20.0, 0.001));
      expect(venta.saldoPendiente, 0);
      expect(venta.vuelto, closeTo(30.0, 0.001));
      expect(venta.metodoPago, 'efectivo');
      expect(venta.pagos.single.metodoCodigo, 'efectivo');
    });

    test('fiado 100%: sin pagos y saldo igual al total', () {
      agregarLineaBase();
      notifier().setMetodoPago('fiado');

      final venta = notifier().buildVenta(
        cajaId: 1,
        usuarioId: 1,
        clienteId: 7,
      );

      expect(venta.tipo, 'fiado');
      expect(venta.clienteId, 7);
      expect(venta.pagos, isEmpty);
      expect(venta.montoPagado, 0);
      expect(venta.saldoPendiente, closeTo(20.0, 0.001));
    });

    test('fiado sin cliente: ValidationException', () {
      agregarLineaBase();
      notifier().setMetodoPago('fiado');

      expect(
        () => notifier().buildVenta(cajaId: 1, usuarioId: 1),
        throwsA(isA<ValidationException>()),
      );
    });

    test('mixto con saldo exige cliente y pasa a fiado', () {
      agregarLineaBase();
      notifier().setMetodoPago('mixto');
      notifier().setMixtoEfectivo(10);

      expect(
        () => notifier().buildVenta(cajaId: 1, usuarioId: 1),
        throwsA(isA<ValidationException>()),
      );

      final venta = notifier().buildVenta(
        cajaId: 1,
        usuarioId: 1,
        clienteId: 3,
      );

      expect(venta.tipo, 'fiado');
      expect(venta.metodoPago, 'mixto');
      expect(venta.montoPagado, closeTo(10, 0.001));
      expect(venta.pagos.single.metodoCodigo, 'efectivo');
    });

    test('mixto completo: dos líneas y sin saldo', () {
      agregarLineaBase();
      notifier().setMetodoPago('mixto');
      notifier().setMixtoEfectivo(10);
      notifier().setMixtoDigital(10); // total 20 (sin cargo extra)
      notifier().setReferencia('123456');

      final venta = notifier().buildVenta(cajaId: 1, usuarioId: 1);

      expect(venta.tipo, 'venta');
      expect(venta.pagos.length, 2);
      expect(venta.saldoPendiente, 0);
      expect(venta.pagos.last.referencia, '123456');
    });

    test('stock negativo: la línea se marca y buildVenta no bloquea', () {
      notifier().addLine(
        const CartLine(
          productoId: 9,
          nombre: 'Producto sin stock',
          precioUnitario: 5,
          cantidad: 3,
          stockDisponible: 1,
        ),
      );

      final estado = container.read(posCartProvider);
      expect(estado.tieneStockNegativo, isTrue);

      final venta = notifier().buildVenta(cajaId: 1, usuarioId: 1);
      expect(venta.items.single.stockNegativo, isTrue);
    });
  });
}
