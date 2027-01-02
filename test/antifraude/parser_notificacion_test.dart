import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/features/antifraude/dominio/pago_detectado.dart';
import 'package:fluxo_go/features/antifraude/parsers/parser_notificacion.dart';

void main() {
  group('MontoPago.parsear', () {
    test('formatos peruanos mixtos', () {
      expect(MontoPago.parsear('15.50'), 15.50);
      expect(MontoPago.parsear('1,250.00'), 1250.00);
      expect(MontoPago.parsear('15,50'), 15.50);
      expect(MontoPago.parsear('S/ 1,250.00'), 1250.00);
      expect(MontoPago.parsear(''), isNull);
    });
  });

  group('ParserNotificacionPago — Yape', () {
    const paquete = AppsPago.yape;

    test('ejemplo del documento: nombre, monto y código', () {
      final r = ParserNotificacionPago.parsear(
        packageName: paquete,
        titulo: 'Yape',
        texto: 'Juan P. te envió un pago por S/ 15.50. El cód. de seguridad es: 482',
        postTime: DateTime(2026, 1, 2, 10, 30, 15),
      );
      expect(r, isNotNull);
      expect(r!.origen, 'yape');
      expect(r.monto, 15.50);
      expect(r.nombreRemitente, 'Juan P.');
      expect(r.codigoSeguridad, '482');
      expect(r.paqueteApp, paquete);
    });

    test('ignora pagos ENVIADOS (salidas)', () {
      final r = ParserNotificacionPago.parsear(
        packageName: paquete,
        titulo: 'Yape',
        texto: 'Enviaste un pago por S/ 20.00 a María López.',
      );
      expect(r, isNull);
    });

    test('ignora apps fuera de la whitelist', () {
      final r = ParserNotificacionPago.parsear(
        packageName: 'com.whatsapp',
        titulo: 'Yape',
        texto: 'Juan P. te envió un pago por S/ 15.50.',
      );
      expect(r, isNull);
    });

    test('ignora texto sin patrón de recepción aunque tenga monto', () {
      final r = ParserNotificacionPago.parsear(
        packageName: paquete,
        titulo: 'Yape',
        texto: 'Oferta Yape: gana S/ 100.00 esta semana.',
      );
      expect(r, isNull);
    });
  });

  group('ParserNotificacionPago — banco/Plin genérico', () {
    test('abono BBVA con monto', () {
      final r = ParserNotificacionPago.parsear(
        packageName: AppsPago.bbva,
        titulo: 'BBVA',
        texto: 'Recibiste un abono por S/ 88.00 en tu cuenta.',
      );
      expect(r, isNotNull);
      expect(r!.origen, 'bbva');
      expect(r.monto, 88.0);
    });
  });

  group('PagoHuella.entrada', () {
    test('redondea al minuto y cambia con el monto', () {
      final a = PagoHuella.entrada(
        paqueteApp: AppsPago.yape,
        monto: 15.50,
        codigo: '482',
        postTime: DateTime.utc(2026, 1, 2, 15, 30, 12),
      );
      final b = PagoHuella.entrada(
        paqueteApp: AppsPago.yape,
        monto: 15.50,
        codigo: '482',
        postTime: DateTime.utc(2026, 1, 2, 15, 30, 55),
      );
      final c = PagoHuella.entrada(
        paqueteApp: AppsPago.yape,
        monto: 20.00,
        codigo: '482',
        postTime: DateTime.utc(2026, 1, 2, 15, 30, 30),
      );
      expect(a, b, reason: 'mismo minuto → misma entrada canónica');
      expect(a == c, isFalse);
      expect(a, contains('com.bcp.innovacxion.yapeapp'));
      expect(a, contains('202601021530'));
    });
  });
}
