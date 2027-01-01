import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/reports/data/datasources/reporte_local_datasource.dart';
import 'package:fluxo_go/features/reports/data/repositories/reporte_repository_impl.dart';
import 'package:fluxo_go/features/reports/domain/entities/producto_mas_vendido.dart';
import 'package:fluxo_go/features/reports/domain/entities/resumen_caja_dia.dart';
import 'package:fluxo_go/features/reports/domain/entities/resumen_dia.dart';
import 'package:fluxo_go/features/reports/domain/repositories/reporte_repository.dart';
import 'package:fluxo_go/features/reports/domain/services/resumen_dia_formatter.dart';
import 'package:fluxo_go/features/reports/domain/usecases/obtener_resumen_dia.dart';
import 'package:fluxo_go/features/sales/data/datasources/venta_local_datasource.dart';
import 'package:fluxo_go/features/sales/data/repositories/venta_repository_impl.dart';
import 'package:fluxo_go/features/sales/domain/entities/item_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/pago_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/venta.dart';
import 'package:fluxo_go/features/sales/domain/repositories/venta_repository.dart';
import 'package:fluxo_go/features/sales/domain/usecases/anular_venta.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // =============================================================
  // GROUP 1: formateador (domain puro, sin BD)
  // =============================================================
  group('ResumenDiaFormatter', () {
    test('genera texto con ventas, métodos, cajas, top, fiados y avisos', () {
      // No puede ser `const`: DateTime no tiene constructor const.
      final resumen = ResumenDia(
        fecha: DateTime(2026, 12, 30),
        numVentas: 4,
        totalVentas: 150,
        numAnuladas: 1,
        totalAnulado: 30,
        totalesPorMetodo: const [
          MetodoTotal(codigo: 'efectivo', monto: 91),
          MetodoTotal(codigo: 'yape', monto: 14),
          MetodoTotal(codigo: 'plin', monto: 0),
          MetodoTotal(codigo: 'tarjeta', monto: 0),
          MetodoTotal(codigo: 'transferencia', monto: 0),
          MetodoTotal(codigo: 'fiado', monto: 0),
          MetodoTotal(codigo: 'mixto', monto: 0),
        ],
        totalMixtoInformativo: 0,
        topProductos: const [
          ProductoMasVendido(
            productoId: 1,
            nombre: 'Arroz',
            cantidad: 15,
            total: 105,
          ),
        ],
        avisosStockNegativo: 1,
        productosStockNegativo: ['Arroz'],
        numFiados: 1,
        totalFiado: 45,
        saldoPendienteFiados: 45,
        cajas: const [
          ResumenCajaDia(
            cajaId: 1,
            nombre: 'Caja 1',
            estado: 'abierta',
            saldoInicial: 100,
            ventasEfectivo: 91,
            saldoEsperado: 191,
          ),
        ],
      );

      final texto = ResumenDiaFormatter.formatear(resumen);

      expect(texto, contains('Resumen del día 30/12/2026'));
      expect(texto, contains('Ventas vigentes : 4'));
      expect(texto, contains('Efectivo'));
      expect(texto, contains('91.00'));
      expect(texto, contains('Yape'));
      expect(texto, contains('14.00'));
      expect(texto, contains('1. Arroz x15'));
      expect(texto, contains('105.00'));
      expect(texto, contains('CAJAS DEL DÍA'));
      expect(texto, contains('Esperado'));
      expect(texto, contains('191.00'));
      expect(texto, contains('— (turno abierto)'));
      expect(texto, contains('FIADOS DEL DÍA'));
      expect(texto, contains('45.00'));
      expect(texto, contains('STOCK NEGATIVO'));
      expect(texto, contains('Arroz'));
    });
  });

  // =============================================================
  // GROUP 2: agregaciones del datasource contra Drift en memoria
  // =============================================================
  group('resumenDia contra Drift en memoria', () {
    late app_db.AppDatabase db;
    late ReporteRepository reportes;
    late VentaRepository ventas;
    late ObtenerResumenDia resumenDia;
    late AnularVenta anular;

    late int adminId;
    late int cajeroId;
    late int cajaId;
    late int arrozId;
    late int aceiteId;
    late int clienteId;

    final hoy = DateTime.now();

    setUp(() async {
      db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
      reportes = ReporteRepositoryImpl(ReporteLocalDatasource(db));
      ventas = VentaRepositoryImpl(VentaLocalDatasource(db));
      resumenDia = ObtenerResumenDia(reportes);
      anular = AnularVenta(ventas);

      adminId = await db
          .into(db.usuarios)
          .insert(
            const app_db.UsuariosCompanion(
              username: Value('admin'),
              rol: Value('admin'),
              pinHash: Value('x'),
            ),
          );
      cajeroId = await db
          .into(db.usuarios)
          .insert(
            const app_db.UsuariosCompanion(
              username: Value('cajero'),
              pinHash: Value('x'),
            ),
          );

      for (final m in const [
        ('efectivo', true),
        ('yape', false),
        ('plin', false),
        ('tarjeta', false),
        ('transferencia', false),
        ('fiado', false),
        ('mixto', false),
      ]) {
        await db
            .into(db.metodosPago)
            .insert(
              app_db.MetodosPagoCompanion(
                codigo: Value(m.$1),
                nombre: Value(m.$1),
                afectaCajaFisica: Value(m.$2),
              ),
            );
      }

      arrozId = await db
          .into(db.productos)
          .insert(
            const app_db.ProductosCompanion(
              codigoBarras: Value('7750000000001'),
              nombre: Value('Arroz'),
              precioVenta: Value(7),
              stockActual: Value(10),
              stockMinimo: Value(2),
            ),
          );
      aceiteId = await db
          .into(db.productos)
          .insert(
            const app_db.ProductosCompanion(
              codigoBarras: Value('7750000000002'),
              nombre: Value('Aceite'),
              precioVenta: Value(15),
              stockActual: Value(10),
              stockMinimo: Value(2),
            ),
          );

      clienteId = await db
          .into(db.clientes)
          .insert(const app_db.ClientesCompanion(nombre: Value('Juan')));

      cajaId = await db
          .into(db.cajas)
          .insert(
            app_db.CajasCompanion(
              nombre: const Value('Caja 1'),
              estado: const Value('abierta'),
              saldoInicial: const Value(100),
              saldoActual: const Value(100),
              usuarioId: Value(adminId),
              fechaApertura: Value(DateTime.now()),
            ),
          );
    });

    tearDown(() async {
      await db.close();
    });

    ItemVenta item(
      int productoId,
      String nombre,
      double cantidad,
      double subtotal,
    ) => ItemVenta(
      productoId: productoId,
      nombreSnapshot: nombre,
      precioUnitario: subtotal / cantidad,
      cantidad: cantidad,
      subtotal: subtotal,
      descuentoLinea: 0,
    );

    Venta venta({
      required String folio,
      required String metodoPago,
      required double total,
      required List<ItemVenta> items,
      required List<PagoVenta> pagos,
      int? clienteIdVenta,
      double vuelto = 0,
      DateTime? fecha,
    }) {
      final esFiado = metodoPago == 'fiado';
      return Venta(
        folio: folio,
        tipo: esFiado ? 'fiado' : 'venta',
        clienteId: clienteIdVenta,
        cajaId: cajaId,
        usuarioId: cajeroId,
        subtotal: total,
        descuento: 0,
        impuesto: 0,
        total: total,
        metodoPago: metodoPago,
        montoPagado: esFiado ? 0 : total,
        saldoPendiente: esFiado ? total : 0,
        vuelto: vuelto,
        estado: 'completada',
        sincronizado: false,
        fecha: fecha ?? DateTime.now(),
        items: items,
        pagos: pagos,
      );
    }

    PagoVenta pago(
      String metodo,
      double monto, {
      double recibido = 0,
      double vuelto = 0,
    }) => PagoVenta(
      ventaId: 0,
      metodoCodigo: metodo,
      monto: monto,
      montoRecibido: recibido,
      vuelto: vuelto,
      estadoVerificacion: 'verificado',
      fecha: DateTime.now(),
    );

    Future<int> idPorFolio(String folio) async {
      final row = await (db.select(
        db.ventas,
      )..where((t) => t.folio.equals(folio))).getSingle();
      return row.id;
    }

    test('agrega vigentes, descarta anuladas, top, stock y fiados', () async {
      // V1 efectivo 21 (Arroz x3) — caja física.
      await ventas.registrarVenta(
        venta(
          folio: 'V-R1',
          metodoPago: 'efectivo',
          total: 21,
          items: [item(arrozId, 'Arroz', 3, 21)],
          pagos: [pago('efectivo', 21, recibido: 50, vuelto: 29)],
          vuelto: 29,
        ),
      );
      // V2 yape 14 (Arroz x2).
      await ventas.registrarVenta(
        venta(
          folio: 'V-R2',
          metodoPago: 'yape',
          total: 14,
          items: [item(arrozId, 'Arroz', 2, 14)],
          pagos: [pago('yape', 14)],
        ),
      );
      // V3 fiado 30 (Aceite x2) — se anulará.
      await ventas.registrarVenta(
        venta(
          folio: 'V-R3',
          metodoPago: 'fiado',
          total: 30,
          items: [item(aceiteId, 'Aceite', 2, 30)],
          pagos: const [],
          clienteIdVenta: clienteId,
        ),
      );
      // V4 efectivo 70 (Arroz x10) → stock Arroz queda en -5.
      await ventas.registrarVenta(
        venta(
          folio: 'V-R4',
          metodoPago: 'efectivo',
          total: 70,
          items: [item(arrozId, 'Arroz', 10, 70)],
          pagos: [pago('efectivo', 70, recibido: 70)],
        ),
      );
      // V5 fiado 45 (Aceite x3) — vigente.
      await ventas.registrarVenta(
        venta(
          folio: 'V-R5',
          metodoPago: 'fiado',
          total: 45,
          items: [item(aceiteId, 'Aceite', 3, 45)],
          pagos: const [],
          clienteIdVenta: clienteId,
        ),
      );

      // Anular V3 (fiado): no debe contar en nada salvo el contador.
      final idV3 = await idPorFolio('V-R3');
      await anular.call(
        ventaId: idV3,
        motivo: 'Error de cobro',
        usuarioId: adminId,
      );

      final r = await resumenDia.call(fecha: hoy);

      // Ventas y anuladas.
      expect(r.numVentas, 4);
      expect(r.totalVentas, 150); // 21+14+70+45
      expect(r.numAnuladas, 1);
      expect(r.totalAnulado, 30);

      // Totales por método: la fiado anulada no aporta; V5 fiado
      // 100% no tiene pagos (convención del corte).
      expect(r.totalDeMetodo('efectivo'), 91); // 21+70
      expect(r.totalDeMetodo('yape'), 14);
      expect(r.totalDeMetodo('fiado'), 0);
      expect(r.totalDeMetodo('mixto'), 0);
      expect(r.totalMixtoInformativo, 0);

      // Top: solo vigentes (Aceite queda con 3 de V5; V3 anulada).
      expect(r.topProductos, hasLength(2));
      expect(r.topProductos.first.nombre, 'Arroz');
      expect(r.topProductos.first.cantidad, 15);
      expect(r.topProductos.first.total, 105);
      expect(r.topProductos[1].nombre, 'Aceite');
      expect(r.topProductos[1].cantidad, 3);

      // Stock negativo informativo.
      expect(r.avisosStockNegativo, 1);
      expect(r.productosStockNegativo, contains('Arroz'));

      // Traza de fiados vigentes.
      expect(r.numFiados, 1);
      expect(r.totalFiado, 45);
      expect(r.saldoPendienteFiados, 45);

      // Comparativa de caja (turno abierto, sin corte).
      expect(r.cajas, hasLength(1));
      final caja = r.cajas.first;
      expect(caja.nombre, 'Caja 1');
      expect(caja.estado, 'abierta');
      expect(caja.saldoInicial, 100);
      expect(caja.ventasEfectivo, 91);
      expect(caja.saldoEsperado, 191);
      expect(caja.saldoReal, isNull);
      expect(caja.diferencia, isNull);
      expect(caja.corteEstado, isNull);
      expect(caja.tieneCorte, isFalse);
    });

    test(
      'anulación post-cierre ajusta la comparativa (esperado bajó)',
      () async {
        await ventas.registrarVenta(
          venta(
            folio: 'V-R6',
            metodoPago: 'efectivo',
            total: 21,
            items: [item(arrozId, 'Arroz', 3, 21)],
            pagos: [pago('efectivo', 21, recibido: 50, vuelto: 29)],
            vuelto: 29,
          ),
        );

        // Cierre manual del turno con corte cuadrado (real 121).
        await (db.update(db.cajas)..where((t) => t.id.equals(cajaId))).write(
          const app_db.CajasCompanion(
            estado: Value('cerrada'),
            saldoActual: Value(121),
          ),
        );
        await db
            .into(db.corteCaja)
            .insert(
              app_db.CorteCajaCompanion(
                cajaId: Value(cajaId),
                saldoEsperado: const Value(121),
                saldoReal: const Value(121),
                diferencia: const Value(0),
                estado: const Value('cuadrado'),
                usuarioId: Value(adminId),
              ),
            );

        // Anulación posterior al cierre.
        final idV6 = await idPorFolio('V-R6');
        await anular.call(
          ventaId: idV6,
          motivo: 'Anulación post cierre',
          usuarioId: adminId,
        );

        final r = await resumenDia.call(fecha: hoy);

        final caja = r.cajas.first;
        expect(caja.estado, 'cerrada');
        // Efectivo ya no cuenta la venta anulada.
        expect(caja.ventasEfectivo, 0);
        expect(caja.saldoEsperado, 100); // solo apertura
        expect(caja.saldoReal, 121); // el corte histórico se conserva
        expect(caja.diferencia, 21); // ajustada: real - esperado
        expect(caja.corteEstado, 'cuadrado');
        expect(caja.tieneCorte, isTrue);

        // La venta anulada solo aparece en el contador.
        expect(r.numVentas, 0);
        expect(r.numAnuladas, 1);
        expect(r.totalAnulado, 21);
      },
    );

    test('normaliza el día completo (incluye 23:30, excluye ayer)', () async {
      final tarde = DateTime(hoy.year, hoy.month, hoy.day, 23, 30);
      final ayer = hoy.subtract(const Duration(days: 1));

      await ventas.registrarVenta(
        venta(
          folio: 'V-R7',
          metodoPago: 'efectivo',
          total: 7,
          items: [item(arrozId, 'Arroz', 1, 7)],
          pagos: [pago('efectivo', 7, recibido: 7)],
          fecha: tarde,
        ),
      );
      await ventas.registrarVenta(
        venta(
          folio: 'V-R8',
          metodoPago: 'efectivo',
          total: 14,
          items: [item(arrozId, 'Arroz', 2, 14)],
          pagos: [pago('efectivo', 14, recibido: 14)],
          fecha: ayer,
        ),
      );

      // Se pide el día de hoy a mediodía: el rango normalizado debe
      // cubrir hasta 23:59:59.999 y excluir ayer.
      final mediodia = DateTime(hoy.year, hoy.month, hoy.day, 12, 0);
      final r = await resumenDia.call(fecha: mediodia);

      expect(r.numVentas, 1);
      expect(r.totalVentas, 7);
    });
  });
}
