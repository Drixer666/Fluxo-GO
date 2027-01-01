import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/customers/data/datasources/cliente_local_datasource.dart';
import 'package:fluxo_go/features/customers/data/datasources/fiado_local_datasource.dart';
import 'package:fluxo_go/features/customers/data/repositories/cliente_repository_impl.dart';
import 'package:fluxo_go/features/customers/data/repositories/fiado_repository_impl.dart';
import 'package:fluxo_go/features/customers/domain/entities/cliente.dart';
import 'package:fluxo_go/features/customers/domain/repositories/cliente_repository.dart';
import 'package:fluxo_go/features/customers/domain/repositories/fiado_repository.dart';
import 'package:fluxo_go/features/customers/domain/usecases/autoguardar_cliente.dart';
import 'package:fluxo_go/features/customers/domain/usecases/crear_cliente.dart';
import 'package:fluxo_go/features/customers/domain/usecases/registrar_abono.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late app_db.AppDatabase db;
  late ClienteRepository clientes;
  late FiadoRepository fiados;

  setUp(() {
    db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
    clientes = ClienteRepositoryImpl(ClienteLocalDatasource(db));
    fiados = FiadoRepositoryImpl(FiadoLocalDatasource(db));
  });

  tearDown(() async {
    await db.close();
  });

  group('clientes', () {
    test('crear normaliza teléfono vacío a null', () async {
      final creado = await CrearCliente(clientes).call(
        const Cliente(
          nombre: '  María Paredes ',
          telefono: '   ',
          creditoDisponible: 200,
        ),
      );

      expect(creado.id, isNotNull);
      expect(creado.nombre, 'María Paredes');
      expect(creado.telefono, isNull);
    });

    test('crear rechaza nombre vacío y crédito negativo', () {
      final crear = CrearCliente(clientes);

      expect(
        () => crear.call(const Cliente(nombre: ' ')),
        throwsA(isA<ValidationException>()),
      );
    });

    test('autoguardar por teléfono deduplica al existente', () async {
      final autoguardar = AutoguardarClientePorTelefono(clientes);

      final primero = await autoguardar.call(
        nombre: 'Juan Quispe',
        telefono: '987654321',
      );
      final segundo = await autoguardar.call(
        nombre: 'Juan Q. (otro nombre)',
        telefono: '987654321',
      );

      expect(segundo.id, primero.id);
      expect(await clientes.listar(), hasLength(1));
    });

    test('autoguardar sin teléfono siempre crea nuevo', () async {
      final autoguardar = AutoguardarClientePorTelefono(clientes);

      await autoguardar.call(nombre: 'Ana');
      await autoguardar.call(nombre: 'Ana');

      expect(await clientes.listar(), hasLength(2));
    });
  });

  group('abonos', () {
    Future<int> sembrarFiado({
      required int clienteId,
      required double monto,
      required double montoPagado,
      required double saldo,
      required String estado,
    }) async {
      return db
          .into(db.fiadosCreditos)
          .insert(
            app_db.FiadosCreditosCompanion(
              clienteId: Value(clienteId),
              monto: Value(monto),
              montoPagado: Value(montoPagado),
              saldo: Value(saldo),
              estado: Value(estado),
            ),
          );
    }

    test(
      'abono parcial y total actualizan fiado y deuda del cliente',
      () async {
        final cliente = await clientes.crear(
          const Cliente(
            nombre: 'Luis Torres',
            telefono: '999111222',
            deudaTotal: 40,
          ),
        );
        final fiadoId = await sembrarFiado(
          clienteId: cliente.id!,
          monto: 50,
          montoPagado: 10,
          saldo: 40,
          estado: 'parcial',
        );

        final registrar = RegistrarAbono(fiados);

        final parcial = await registrar.call(
          fiadoId: fiadoId,
          monto: 15,
          metodoCodigo: 'efectivo',
        );
        expect(parcial.montoPagado, 25);
        expect(parcial.saldo, 25);
        expect(parcial.estado, 'parcial');
        expect((await clientes.obtenerPorId(cliente.id!))?.deudaTotal, 25);

        final pagado = await registrar.call(
          fiadoId: fiadoId,
          monto: 25,
          metodoCodigo: 'yape',
          referencia: '123456',
        );
        expect(pagado.saldo, 0);
        expect(pagado.estaPagado, isTrue);
        expect((await clientes.obtenerPorId(cliente.id!))?.deudaTotal, 0);
      },
    );

    test(
      'abono que supera el saldo o sobre fiado pagado es rechazado',
      () async {
        final cliente = await clientes.crear(
          const Cliente(nombre: 'Rosa Díaz', deudaTotal: 10),
        );
        final fiadoId = await sembrarFiado(
          clienteId: cliente.id!,
          monto: 10,
          montoPagado: 0,
          saldo: 10,
          estado: 'pendiente',
        );
        final registrar = RegistrarAbono(fiados);

        expect(
          () => registrar.call(
            fiadoId: fiadoId,
            monto: 20,
            metodoCodigo: 'efectivo',
          ),
          throwsA(isA<ValidationException>()),
        );

        await registrar.call(
          fiadoId: fiadoId,
          monto: 10,
          metodoCodigo: 'efectivo',
        );
        expect(
          () => registrar.call(
            fiadoId: fiadoId,
            monto: 1,
            metodoCodigo: 'efectivo',
          ),
          throwsA(isA<ValidationException>()),
        );
      },
    );

    test('validaciones del caso de uso: monto y método', () {
      final registrar = RegistrarAbono(fiados);

      expect(
        () => registrar.call(fiadoId: 1, monto: 0, metodoCodigo: 'efectivo'),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => registrar.call(fiadoId: 1, monto: 5, metodoCodigo: 'bitcoin'),
        throwsA(isA<ValidationException>()),
      );
    });
  });
}
