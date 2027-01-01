import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/cash_drawer/data/datasources/caja_local_datasource.dart';
import 'package:fluxo_go/features/cash_drawer/data/datasources/gasto_local_datasource.dart';
import 'package:fluxo_go/features/sales/domain/services/esc_pos_ticket.dart';
import 'package:fluxo_go/features/settings/data/datasources/metodos_pago_datasource.dart';

void main() {
  group('Fase 2 — metodos_pago configurables', () {
    late app_db.AppDatabase db;
    late MetodosPagoDatasource ds;

    setUp(() {
      db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
      ds = MetodosPagoDatasource(db);
    });

    tearDown(() async => db.close());

    test('asegura los 5 defaults una sola vez', () async {
      final primera = await ds.listar();
      final codigos =
          primera.map((m) => m.codigo).toSet();
      expect(
        codigos,
        containsAll(['efectivo', 'yape', 'plin', 'transferencia', 'tarjeta']),
      );
      final efectivo = primera.firstWhere((m) => m.codigo == 'efectivo');
      expect(efectivo.esPredeterminado, isTrue);
      expect(efectivo.afectaCajaFisica, isTrue);
      final segunda = await ds.listar();
      expect(segunda.length, primera.length); // idempotente
    });

    test('crear genera slug único y queda al final', () async {
      await ds.listar();
      final creado = await ds.crear(
        nombre: 'Pago QR',
        grupo: 'digital',
        requiereReferencia: true,
      );
      expect(creado.codigo, 'pago_qr');
      expect(creado.activo, isTrue);
      final otro = await ds.crear(nombre: 'Pago QR', grupo: 'otro');
      expect(otro.codigo, 'pago_qr_2');
      expect(otro.orden, greaterThan(creado.orden));
    });

    test('predeterminado es único y mover reordena', () async {
      final lista = await ds.listar();
      final yapeId = lista.firstWhere((m) => m.codigo == 'yape').id!;
      await ds.marcarPredeterminado(yapeId);
      final tras = await ds.listar();
      expect(
        tras.where((m) => m.esPredeterminado).map((m) => m.codigo),
        ['yape'],
      );
      // La tarjeta (última) sube un lugar.
      final tarjeta = tras.firstWhere((m) => m.codigo == 'tarjeta');
      await ds.mover(tarjeta.id!, -1);
      final reordenada = await ds.listar();
      final idxTarjeta =
          reordenada.indexWhere((m) => m.codigo == 'tarjeta');
      final idxTran =
          reordenada.indexWhere((m) => m.codigo == 'transferencia');
      expect(idxTarjeta, lessThan(idxTran));
    });
  });

  group('Fase 2 — gastos de caja', () {
    late app_db.AppDatabase db;
    late GastoLocalDatasource gastos;
    late MetodosPagoDatasource metodos;
    late CajaLocalDatasource cajas;
    late int turnoId;
    late int efectivoId;
    late int yapeId;

    setUp(() async {
      db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
      gastos = GastoLocalDatasource(db);
      metodos = MetodosPagoDatasource(db);
      cajas = CajaLocalDatasource(db);
      final uid = await db.into(db.usuarios).insert(
            const app_db.UsuariosCompanion.insert(
              username: 'admin',
              pinHash: 'x',
            ),
          );
      turnoId = await db.into(db.cajas).insert(
            app_db.CajasCompanion(
              nombre: const Value('Caja 1'),
              saldoInicial: const Value(100),
              usuarioId: Value(uid),
            ),
          );
      final lista = await metodos.listar();
      efectivoId = lista.firstWhere((m) => m.codigo == 'efectivo').id!;
      yapeId = lista.firstWhere((m) => m.codigo == 'yape').id!;
    });

    tearDown(() async => db.close());

    test('registrar, listar, editar y anular', () async {
      final g = await gastos.registrar(
        turnoCajaId: turnoId,
        monto: 25,
        concepto: 'Pasajes al mayorista',
        categoria: 'pasaje',
        metodoPagoId: efectivoId,
      );
      expect(g.id, isNotNull);
      expect(await gastos.listarPorTurno(turnoId), hasLength(1));
      await gastos.actualizar(
        g.id!,
        monto: 30,
        concepto: 'Pasajes (ajustado)',
        categoria: 'pasaje',
        metodoPagoId: efectivoId,
      );
      final editado = (await gastos.listarPorTurno(turnoId)).single;
      expect(editado.monto, 30);
      expect(editado.concepto, 'Pasajes (ajustado)');
      await gastos.eliminar(g.id!);
      expect(await gastos.listarPorTurno(turnoId), isEmpty);
    });

    test('solo los egresos en efectivo restan del corte', () async {
      await gastos.registrar(
        turnoCajaId: turnoId,
        monto: 30,
        concepto: 'Compra de gaseosas',
        categoria: 'proveedor',
        metodoPagoId: efectivoId,
      );
      await gastos.registrar(
        turnoCajaId: turnoId,
        monto: 10,
        concepto: 'Pago Yape',
        categoria: 'otro',
        metodoPagoId: yapeId,
      );
      expect(await gastos.totalEfectivoPorTurno(turnoId), 30);
      expect(await gastos.totalPorTurno(turnoId), 40);

      final corte = await cajas.cerrar(turnoId: turnoId, saldoReal: 70);
      // saldoInicial 100 + efectivo cobrado 0 - egresos efectivo 30 = 70
      expect(corte.saldoEsperado, 70);
      expect(corte.totalEgresosEfectivo, 30);
      expect(corte.diferencia, 0);
      expect(corte.estaCuadrado, isTrue);
    });
  });

  group('Fase 2 — ESC/POS omite logo inexistente', () {
    test('buildPrueba sin logo en disco no rompe ni imprime imagen', () async {
      final builder = EscPosTicketBuilder(anchoMm: 58);
      final bytes = await builder.buildPrueba(
        nombreNegocio: 'Bodega X',
        logoRuta: '/ruta/que/no/existe/logo.png',
      );
      expect(bytes.sublist(0, 2), [0x1B, 0x40]); // ESC @
      expect(bytes.contains(0x76), isFalse); // sin GS v 0 (imagen)
      expect(bytes.contains(0x1D), isTrue); // corte GS V sí va
    });
  });
}
