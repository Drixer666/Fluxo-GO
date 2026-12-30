import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/sales/data/datasources/venta_local_datasource.dart';
import 'package:fluxo_go/features/sales/data/repositories/venta_repository_impl.dart';
import 'package:fluxo_go/features/sales/domain/entities/item_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/pago_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/venta.dart';
import 'package:fluxo_go/features/sales/domain/repositories/venta_repository.dart';
import 'package:fluxo_go/features/sales/domain/usecases/anular_venta.dart';
import 'package:fluxo_go/features/sales/domain/usecases/listar_ventas.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late app_db.AppDatabase db;
  late VentaRepository repo;
  late AnularVenta anular;

  late int adminId;
  late int cajeroId;
  late int cajaId;
  late int productoId;
  late int clienteId;

  final fecha = DateTime(2026, 12, 30, 12, 0);

  // Selectores con tipo inferido (sin nombrar las clases generadas
  // por Drift, siguiendo el patrón del proyecto).
  dynamic selectVentas() => db.select(db.ventas);
  dynamic selectProductos() => db.select(db.productos);
  dynamic selectCajas() => db.select(db.cajas);
  dynamic selectClientes() => db.select(db.clientes);
  dynamic selectMovimientos() => db.select(db.movimientosStock);
  dynamic selectFiados() => db.select(db.fiadosCreditos);

  setUp(() async {
    db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
    repo = VentaRepositoryImpl(VentaLocalDatasource(db));
    anular = AnularVenta(repo);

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

    // Métodos de pago: el efectivo afecta caja física, el resto no.
    for (final m in const [
      ('efectivo', true),
      ('yape', false),
      ('plin', false),
      ('tarjeta', false),
      ('transferencia', false),
      ('fiado', false),
      ('mixto', false),
    ]) {
      await db.into(db.metodosPago).insert(
            app_db.MetodosPagoCompanion(
              codigo: Value(m.$1),
              nombre: Value(m.$1),
              afectaCajaFisica: Value(m.$2),
            ),
          );
    }

    cajaId = await db
        .into(db.cajas)
        .insert(
          app_db.CajasCompanion(
            nombre: const Value('Caja 1'),
            estado: const Value('abierta'),
            saldoInicial: const Value(100),
            saldoActual: const Value(100),
            usuarioId: Value(adminId),
          ),
        );

    productoId = await db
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

    clienteId = await db
        .into(db.clientes)
        .insert(const app_db.ClientesCompanion(nombre: Value('Juan Pérez')));
  });

  tearDown(() async {
    await db.close();
  });

  ItemVenta itemArroz({required int cantidad, double subtotal = 21}) =>
      ItemVenta(
        productoId: productoId,
        nombreSnapshot: 'Arroz',
        precioUnitario: 7,
        cantidad: cantidad,
        subtotal: subtotal,
        descuentoLinea: 0,
      );

  Venta ventaEfectivo(String folio) => Venta(
        folio: folio,
        tipo: 'venta',
        cajaId: cajaId,
        usuarioId: cajeroId,
        subtotal: 21,
        descuento: 0,
        impuesto: 0,
        total: 21,
        metodoPago: 'efectivo',
        montoPagado: 21,
        saldoPendiente: 0,
        vuelto: 29,
        estado: 'completada',
        sincronizado: false,
        fecha: fecha,
        items: [itemArroz(cantidad: 3)],
        pagos: [
          PagoVenta(
            ventaId: 0,
            metodoCodigo: 'efectivo',
            monto: 21,
            montoRecibido: 50,
            vuelto: 29,
            estadoVerificacion: 'verificado',
            fecha: fecha,
          ),
        ],
      );

  Future<int> idPorFolio(String folio) async {
    final row = await (selectVentas()..where((t) => t.folio.equals(folio)))
        .getSingle();
    return row.id as int;
  }

  Future<int> stockProducto() async {
    final row =
        await (selectProductos()..where((t) => t.id.equals(productoId)))
            .getSingle();
    return row.stockActual as int;
  }

  Future<double> saldoCaja() async {
    final row =
        await (selectCajas()..where((t) => t.id.equals(cajaId))).getSingle();
    return (row.saldoActual as num).toDouble();
  }

  group('anulación ACID contra Drift en memoria', () {
    test('revierte stock y caja, y deja traza completa', () async {
      await repo.registrarVenta(ventaEfectivo('V-T1'));

      // Estado tras vender: stock 10-3=7, caja 100+21=121.
      expect(await stockProducto(), 7);
      expect(await saldoCaja(), 121);

      final ventaId = await idPorFolio('V-T1');

      await anular.call(
        ventaId: ventaId,
        motivo: 'Cobro duplicado',
        usuarioId: adminId,
      );

      // Stock y caja revertidos.
      expect(await stockProducto(), 10);
      expect(await saldoCaja(), 100);

      // Traza de anulación en la venta (no borrada).
      final row =
          await (selectVentas()..where((t) => t.id.equals(ventaId)))
              .getSingle();
      expect(row.estado, 'anulada');
      expect(row.motivoAnulacion, 'Cobro duplicado');
      expect(row.fechaAnulacion, isNotNull);
      expect(row.anuladaPorId, adminId);

      // Movimiento inverso registrado.
      final movs =
          await (selectMovimientos()..where((t) => t.referenciaId.equals(ventaId)))
              .get();
      expect(movs, hasLength(1));
      expect(movs.single.tipo, 'anulacion');
      expect(movs.single.cantidad, 3);
      expect(movs.single.stockAnterior, 7);
      expect(movs.single.stockNuevo, 10);
      expect(movs.single.motivo, contains('Anulación V-T1: Cobro duplicado'));
      expect(movs.single.usuarioId, adminId);
    });

    test('anular dos veces lanza ValidationException', () async {
      await repo.registrarVenta(ventaEfectivo('V-T2'));
      final ventaId = await idPorFolio('V-T2');

      await anular.call(
        ventaId: ventaId,
        motivo: 'Error de caja',
        usuarioId: adminId,
      );

      expect(
        () => anular.call(
          ventaId: ventaId,
          motivo: 'Otro motivo',
          usuarioId: adminId,
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('anular venta inexistente lanza DatabaseException', () {
      expect(
        () => anular.call(
          ventaId: 99999,
          motivo: 'Prueba',
          usuarioId: adminId,
        ),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('anular fiado cancela la deuda del cliente y el fiado', () async {
      final fiado = Venta(
        folio: 'V-T3',
        tipo: 'fiado',
        clienteId: clienteId,
        cajaId: cajaId,
        usuarioId: cajeroId,
        subtotal: 30,
        descuento: 0,
        impuesto: 0,
        total: 30,
        metodoPago: 'fiado',
        montoPagado: 0,
        saldoPendiente: 30,
        vuelto: 0,
        estado: 'completada',
        sincronizado: false,
        fecha: fecha,
        items: [
          ItemVenta(
            productoId: productoId,
            nombreSnapshot: 'Arroz',
            precioUnitario: 15,
            cantidad: 2,
            subtotal: 30,
            descuentoLinea: 0,
          ),
        ],
      );
      await repo.registrarVenta(fiado);

      // Deuda registrada tras vender a fiado.
      final clienteAntes =
          await (selectClientes()..where((t) => t.id.equals(clienteId)))
              .getSingle();
      expect(clienteAntes.deudaTotal, 30);
      expect(await stockProducto(), 8);

      final ventaId = await idPorFolio('V-T3');

      await anular.call(
        ventaId: ventaId,
        motivo: 'Cliente ya no reconoce la deuda',
        usuarioId: adminId,
      );

      // Fiado anulado con saldo 0 y deuda del cliente en 0.
      final fiadoRow =
          await (selectFiados()..where((t) => t.ventaId.equals(ventaId)))
              .getSingle();
      expect(fiadoRow.estado, 'anulado');
      expect(fiadoRow.saldo, 0);

      final clienteDespues =
          await (selectClientes()..where((t) => t.id.equals(clienteId)))
              .getSingle();
      expect(clienteDespues.deudaTotal, 0);

      // Stock devuelto y caja intacta (fiado no toca caja física).
      expect(await stockProducto(), 10);
      expect(await saldoCaja(), 100);
    });

    test('no toca la caja de un turno ya cerrado', () async {
      await repo.registrarVenta(ventaEfectivo('V-T4'));
      final ventaId = await idPorFolio('V-T4');
      expect(await saldoCaja(), 121);

      // Cierra el turno directamente (el corte es histórico).
      await (db.update(db.cajas)..where((t) => t.id.equals(cajaId)))
          .write(const app_db.CajasCompanion(estado: Value('cerrada')));

      await anular.call(
        ventaId: ventaId,
        motivo: 'Anulación post cierre',
        usuarioId: adminId,
      );

      // Stock sí se revierte; la caja cerrada no se toca.
      expect(await stockProducto(), 10);
      expect(await saldoCaja(), 121);
    });

    test('listarVentasResumen filtra por estado, método y orden', () async {
      await repo.registrarVenta(ventaEfectivo('V-A'));

      final yape = Venta(
        folio: 'V-B',
        tipo: 'venta',
        cajaId: cajaId,
        usuarioId: cajeroId,
        subtotal: 14,
        descuento: 0,
        impuesto: 0,
        total: 14,
        metodoPago: 'yape',
        montoPagado: 14,
        saldoPendiente: 0,
        vuelto: 0,
        estado: 'completada',
        sincronizado: false,
        fecha: fecha.add(const Duration(hours: 1)),
        items: [itemArroz(cantidad: 2, subtotal: 14)],
        pagos: [
          PagoVenta(
            ventaId: 0,
            metodoCodigo: 'yape',
            monto: 14,
            montoRecibido: 0,
            vuelto: 0,
            estadoVerificacion: 'pendiente',
            fecha: fecha,
          ),
        ],
      );
      await repo.registrarVenta(yape);

      final ventaA = await idPorFolio('V-A');
      await anular.call(
        ventaId: ventaA,
        motivo: 'Prueba de filtros',
        usuarioId: adminId,
      );

      final listar = ListarVentas(repo);

      final todas = await listar.call();
      expect(todas, hasLength(2));
      // Más recientes primero (V-B es una hora después de V-A).
      expect(todas.first.folio, 'V-B');

      final anuladas = await listar.call(estado: 'anulada');
      expect(anuladas, hasLength(1));
      expect(anuladas.single.folio, 'V-A');

      final vigentes = await listar.call(estado: 'completada');
      expect(vigentes, hasLength(1));
      expect(vigentes.single.folio, 'V-B');

      final porMetodo = await listar.call(metodoPago: 'yape');
      expect(porMetodo, hasLength(1));
      expect(porMetodo.single.folio, 'V-B');

      // Filtro inválido se rechaza en el caso de uso.
      expect(
        () => listar.call(metodoPago: 'bitcoin'),
        throwsA(isA<ValidationException>()),
      );
    });
  });

  group('validaciones del caso de uso AnularVenta', () {
    test('motivo vacío, corto, ventaId o usuarioId inválidos', () {
      expect(
        () => anular.call(ventaId: 1, motivo: '', usuarioId: adminId),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => anular.call(ventaId: 1, motivo: 'ab', usuarioId: adminId),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () =>
            anular.call(ventaId: 0, motivo: 'Motivo válido', usuarioId: adminId),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => anular.call(ventaId: 1, motivo: 'Motivo válido', usuarioId: 0),
        throwsA(isA<ValidationException>()),
      );
    });
  });
}
