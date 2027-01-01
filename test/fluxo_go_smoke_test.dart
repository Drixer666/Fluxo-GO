import 'dart:ui' show Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/app/app.dart';
import 'package:fluxo_go/features/sales/domain/entities/item_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/pago_venta.dart';

void main() {
  group('ItemVenta (dominio)', () {
    test('calcula totalLinea y admite codigoBarrasSnapshot null', () {
      const item = ItemVenta(
        productoId: 1,
        nombreSnapshot: 'Inca Kola 500ml',
        precioUnitario: 10,
        cantidad: 2,
        subtotal: 20,
        descuentoLinea: 5,
      );

      expect(item.codigoBarrasSnapshot, isNull);
      expect(item.totalLinea, 15);
      expect(item.stockNegativo, isFalse);
    });

    test('rechaza precioUnitario negativo', () {
      expect(
        () => ItemVenta(
          productoId: 1,
          nombreSnapshot: 'Producto',
          precioUnitario: -1,
          cantidad: 1,
          subtotal: 0,
          descuentoLinea: 0,
        ),
        throwsA(isA<AssertionError>()),
      );
    });
  });

  group('PagoVenta (dominio)', () {
    test('rechaza monto negativo', () {
      expect(
        () => PagoVenta(
          ventaId: 1,
          metodoCodigo: 'efectivo',
          monto: -5,
          montoRecibido: 0,
          vuelto: 0,
          estadoVerificacion: 'pendiente',
          fecha: DateTime(2026, 12, 30),
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('generaVuelto cuando hay efectivo recibido mayor al monto', () {
      final pago = PagoVenta(
        ventaId: 1,
        metodoCodigo: 'efectivo',
        monto: 20,
        montoRecibido: 50,
        vuelto: 30,
        estadoVerificacion: 'verificado',
        fecha: DateTime(2026, 12, 30),
      );

      expect(pago.generaVuelto, isTrue);
      expect(pago.afectaCajaFisica, isTrue);
      expect(pago.requiereReferencia, isFalse);
    });
  });

  testWidgets('la app monta y muestra la ruta inicial /pos', (tester) async {
    // Tamaño objetivo Moto G53 (720x1600 @269dpi ≈ 428x952 lógicos):
    // el POS de una pantalla debe montar sin overflow a ese alto.
    tester.view.devicePixelRatio = 1.68;
    tester.view.physicalSize = const Size(720, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const ProviderScope(child: FluxoGoApp()));
    // El fondo ambiental (AppBackground) anima de forma continua:
    // pumpAndSettle esperaría infinitamente. Se bombea un puñado de
    // frames y se verifica el contenido estático de la ruta inicial.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));

    // Header del rediseño 2027: nombre del negocio (sin configurar en
    // tests → fallback «Fluxo GO») + estado del turno («Caja cerrada»
    // sin turno abierto). La pill Nube no aparece en builds sin
    // Supabase configurado (tests).
    expect(find.text('Fluxo GO'), findsOneWidget);
    expect(find.text('Caja cerrada'), findsOneWidget);
  });

  // Pantalla chica (360x640 lógicos): el POS no debe desbordar a
  // ningún alto (overflow = toques rotos y cortes en los bordes).
  testWidgets('el POS monta sin overflow a 360x640', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const ProviderScope(child: FluxoGoApp()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));

    expect(find.text('Fluxo GO'), findsOneWidget);
    expect(find.text('Cobrar'), findsOneWidget);
  });
}
