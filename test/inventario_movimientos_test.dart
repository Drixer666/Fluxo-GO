import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/inventory/data/datasources/movimiento_local_datasource.dart';
import 'package:fluxo_go/features/inventory/data/repositories/movimiento_repository_impl.dart';
import 'package:fluxo_go/features/inventory/domain/repositories/movimiento_repository.dart';
import 'package:fluxo_go/features/inventory/domain/usecases/obtener_historial_producto.dart';
import 'package:fluxo_go/features/inventory/domain/usecases/registrar_ajuste.dart';
import 'package:fluxo_go/features/inventory/domain/usecases/registrar_devolucion.dart';
import 'package:fluxo_go/features/inventory/domain/usecases/registrar_entrada.dart';
import 'package:fluxo_go/features/inventory/domain/usecases/registrar_salida.dart';
import 'package:fluxo_go/features/products/data/datasources/producto_local_datasource.dart';
import 'package:fluxo_go/features/products/data/repositories/producto_repository_impl.dart';
import 'package:fluxo_go/features/products/domain/entities/producto.dart';
import 'package:fluxo_go/features/products/domain/repositories/producto_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late app_db.AppDatabase db;
  late ProductoRepository productos;
  late MovimientoRepository movimientos;

  setUp(() async {
    db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
    productos = ProductoRepositoryImpl(ProductoLocalDatasource(db));
    movimientos = MovimientoRepositoryImpl(MovimientoLocalDatasource(db));
    await db.into(db.usuarios).insert(
          const app_db.UsuariosCompanion(
            username: Value('cajero'),
            pinHash: Value('x'),
          ),
        );
  });

  tearDown(() async {
    await db.close();
  });

  Future<Producto> crearProducto({double stock = 10}) {
    return productos.crear(
      Producto(
        codigoBarras: '775200',
        nombre: 'Galleta Soda',
        precioVenta: 2.5,
        stockActual: stock,
        stockMinimo: 3,
      ),
    );
  }

  group('movimientos contra Drift en memoria', () {
    test(
        'entrada, salida, ajuste absoluto y devolución actualizan stock '
        'y dejan historial ordenado', () async {
      final producto = await crearProducto();
      final id = producto.id!;

      final entrada = await RegistrarEntrada(movimientos).call(
        productoId: id,
        cantidad: 5,
        motivo: 'Compra a proveedor',
        usuarioId: 1,
      );
      expect(entrada.tipo, 'entrada');
      expect(entrada.cantidad, 5);
      expect(entrada.stockAnterior, 10);
      expect(entrada.stockNuevo, 15);

      final salida = await RegistrarSalida(movimientos).call(
        productoId: id,
        cantidad: 3,
        motivo: 'Merma por daño',
        usuarioId: 1,
      );
      expect(salida.stockAnterior, 15);
      expect(salida.stockNuevo, 12);

      final ajuste = await RegistrarAjuste(movimientos).call(
        productoId: id,
        nuevoStock: 20,
        motivo: 'Conteo físico',
        usuarioId: 1,
      );
      expect(ajuste.cantidad, 8);
      expect(ajuste.stockNuevo, 20);

      final devolucion = await RegistrarDevolucion(movimientos).call(
        productoId: id,
        cantidad: 2,
        motivo: 'Devolución de cliente',
        usuarioId: 1,
        referenciaId: 99,
      );
      expect(devolucion.tipo, 'devolucion');
      expect(devolucion.stockNuevo, 22);
      expect(devolucion.referenciaId, 99);

      final actualizado = await productos.obtenerPorId(id);
      expect(actualizado?.stockActual, 22);
      // Versión optimista: 1 (alta) + 4 movimientos.
      expect(actualizado?.version, 5);

      final historial = await ObtenerHistorialProducto(movimientos).call(id);
      expect(
        historial.map((m) => m.tipo),
        ['devolucion', 'ajuste', 'salida', 'entrada'],
      );

      final recientes = await movimientos.listarRecientes();
      expect(recientes, hasLength(4));
      expect(recientes.first.tipo, 'devolucion');
    });

    test('ajuste sin cambio y producto inexistente son rechazados', () async {
      final producto = await crearProducto(stock: 5);

      expect(
        () => RegistrarAjuste(movimientos).call(
          productoId: producto.id!,
          nuevoStock: 5,
          motivo: 'Conteo sin diferencia',
          usuarioId: 1,
        ),
        throwsA(isA<ValidationException>()),
      );

      expect(
        RegistrarEntrada(movimientos).call(
          productoId: 999,
          cantidad: 1,
          motivo: 'Compra',
          usuarioId: 1,
        ),
        throwsA(isA<DatabaseException>()),
      );
    });
  });

  group('validaciones de casos de uso', () {
    test('cantidad y motivo obligatorios', () {
      expect(
        () => RegistrarEntrada(movimientos).call(
          productoId: 1,
          cantidad: 0,
          motivo: 'Compra',
          usuarioId: 1,
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => RegistrarSalida(movimientos).call(
          productoId: 1,
          cantidad: 1,
          motivo: '  ',
          usuarioId: 1,
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => RegistrarDevolucion(movimientos).call(
          productoId: 1,
          cantidad: -1,
          motivo: 'Devolución',
          usuarioId: 1,
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('ajuste rechaza stock negativo e historial rechaza id inválido', () {
      expect(
        () => RegistrarAjuste(movimientos).call(
          productoId: 1,
          nuevoStock: -1,
          motivo: 'Conteo',
          usuarioId: 1,
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => ObtenerHistorialProducto(movimientos).call(0),
        throwsA(isA<ValidationException>()),
      );
    });
  });
}
