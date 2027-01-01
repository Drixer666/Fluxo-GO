import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/cash_drawer/data/datasources/caja_local_datasource.dart';
import 'package:fluxo_go/features/cash_drawer/data/repositories/caja_repository_impl.dart';
import 'package:fluxo_go/features/cash_drawer/domain/repositories/caja_repository.dart';
import 'package:fluxo_go/features/cash_drawer/domain/usecases/abrir_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/usecases/cerrar_caja.dart';
import 'package:fluxo_go/features/cash_drawer/domain/usecases/obtener_caja_activa.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late app_db.AppDatabase db;
  late CajaRepository repo;

  setUp(() async {
    db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
    repo = CajaRepositoryImpl(CajaLocalDatasource(db));
    await db
        .into(db.usuarios)
        .insert(
          const app_db.UsuariosCompanion(
            username: Value('cajero'),
            pinHash: Value('x'),
          ),
        );
  });

  tearDown(() async {
    await db.close();
  });

  group('validaciones de casos de uso', () {
    test('abrir rechaza nombre vacío, usuario inválido y saldo negativo', () {
      final abrir = AbrirCaja(repo);

      expect(
        () => abrir.call(nombre: '  ', usuarioId: 1, saldoInicial: 0),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => abrir.call(nombre: 'Caja 1', usuarioId: 0, saldoInicial: 0),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => abrir.call(nombre: 'Caja 1', usuarioId: 1, saldoInicial: -1),
        throwsA(isA<ValidationException>()),
      );
    });

    test('cerrar rechaza turno inválido y saldo negativo', () {
      final cerrar = CerrarCaja(repo);

      expect(
        () => cerrar.call(turnoId: 0, saldoReal: 0),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => cerrar.call(turnoId: 1, saldoReal: -5),
        throwsA(isA<ValidationException>()),
      );
    });
  });

  group('datasource Drift en memoria', () {
    Future<int> insertarVenta({
      required String folio,
      required int turnoId,
      required double total,
      required String metodoPago,
    }) async {
      return db
          .into(db.ventas)
          .insert(
            app_db.VentasCompanion(
              folio: Value(folio),
              tipo: const Value('venta'),
              cajaId: Value(turnoId),
              usuarioId: const Value(1),
              subtotal: Value(total),
              impuesto: const Value(0),
              total: Value(total),
              metodoPago: Value(metodoPago),
              montoPagado: Value(total),
              fecha: Value(DateTime(2026, 12, 30, 10)),
            ),
          );
    }

    Future<void> insertarPago(
      int ventaId,
      String metodoCodigo,
      double monto,
    ) async {
      await db
          .into(db.pagosVenta)
          .insert(
            app_db.PagosVentaCompanion(
              ventaId: Value(ventaId),
              metodoCodigo: Value(metodoCodigo),
              monto: Value(monto),
              fecha: Value(DateTime(2026, 12, 30, 10)),
            ),
          );
    }

    test('abrir → ventas del turno → cerrar cuadra el efectivo', () async {
      final abrir = AbrirCaja(repo);
      final obtenerActiva = ObtenerCajaActiva(repo);

      expect(await obtenerActiva.call(), isNull);

      final turno = await abrir.call(
        nombre: 'Caja 1',
        usuarioId: 1,
        saldoInicial: 100,
      );
      expect(turno.id, isNotNull);
      expect(turno.estaAbierta, isTrue);
      expect(turno.saldoActual, 100);

      // Segundo intento de apertura con una abierta: rechazado.
      expect(
        () => abrir.call(nombre: 'Caja 2', usuarioId: 1, saldoInicial: 0),
        throwsA(isA<ValidationException>()),
      );

      final ventaMixta = await insertarVenta(
        folio: 'V-TEST-MIXTA',
        turnoId: turno.id!,
        total: 50,
        metodoPago: 'mixto',
      );
      await insertarPago(ventaMixta, 'efectivo', 30);
      await insertarPago(ventaMixta, 'yape', 20);

      final ventaEfectivo = await insertarVenta(
        folio: 'V-TEST-EFE',
        turnoId: turno.id!,
        total: 20,
        metodoPago: 'efectivo',
      );
      await insertarPago(ventaEfectivo, 'efectivo', 20);

      // Esperado: 100 inicial + 50 en efectivo (30 mixto + 20 efectivo).
      final corte = await CerrarCaja(repo)
          .call(turnoId: turno.id!, saldoReal: 150);

      expect(corte.totalEfectivo, 50);
      expect(corte.totalYape, 20);
      expect(corte.totalMixto, 50);
      expect(corte.saldoEsperado, 150);
      expect(corte.diferencia, 0);
      expect(corte.estaCuadrado, isTrue);

      expect(await obtenerActiva.call(), isNull);
      expect(await repo.listarCortes(), hasLength(1));

      // Cerrar dos veces el mismo turno: rechazado.
      expect(
        () => CerrarCaja(repo).call(turnoId: turno.id!, saldoReal: 150),
        throwsA(isA<ValidationException>()),
      );
    });
  });
}
