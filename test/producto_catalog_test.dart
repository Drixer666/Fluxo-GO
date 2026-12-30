import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/products/data/datasources/producto_local_datasource.dart';
import 'package:fluxo_go/features/products/data/repositories/producto_repository_impl.dart';
import 'package:fluxo_go/features/products/domain/entities/producto.dart';
import 'package:fluxo_go/features/products/domain/repositories/producto_repository.dart';
import 'package:fluxo_go/features/products/domain/usecases/actualizar_producto.dart';
import 'package:fluxo_go/features/products/domain/usecases/buscar_productos.dart';
import 'package:fluxo_go/features/products/domain/usecases/crear_producto.dart';
import 'package:fluxo_go/features/products/domain/usecases/listar_productos.dart';

/// Repositorio falso en memoria para probar los casos de uso sin BD.
class _FakeProductoRepository implements ProductoRepository {
  final List<Producto> _items = [];
  int _nextId = 1;

  @override
  Future<Producto> crear(Producto producto) async {
    if (_items.any((p) => p.codigoBarras == producto.codigoBarras)) {
      throw DatabaseException('codigo duplicado');
    }
    final creado = producto.copyWith(id: _nextId++);
    _items.add(creado);
    return creado;
  }

  @override
  Future<Producto> actualizar(Producto producto) async {
    final index = _items.indexWhere((p) => p.id == producto.id);
    if (index < 0) {
      throw DatabaseException('no encontrado');
    }
    final actualizado = producto.copyWith(
      version: _items[index].version + 1,
    );
    _items[index] = actualizado;
    return actualizado;
  }

  @override
  Future<List<Producto>> listar({bool soloActivos = true}) async {
    return soloActivos
        ? _items.where((p) => p.activo).toList()
        : List.of(_items);
  }

  @override
  Future<List<Producto>> buscar(String query) async {
    final q = query.toLowerCase();
    return _items
        .where(
          (p) =>
              p.activo &&
              (p.codigoBarras.toLowerCase().contains(q) ||
                  p.nombre.toLowerCase().contains(q)),
        )
        .toList();
  }

  @override
  Future<Producto?> obtenerPorCodigo(String codigoBarras) async {
    for (final p in _items) {
      if (p.codigoBarras == codigoBarras) return p;
    }
    return null;
  }

  @override
  Future<Producto?> obtenerPorId(int id) async {
    for (final p in _items) {
      if (p.id == id) return p;
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('casos de uso con repositorio fake', () {
    late _FakeProductoRepository repo;

    setUp(() {
      repo = _FakeProductoRepository();
    });

    test('crear normaliza trim y asigna id', () async {
      final creado = await CrearProducto(repo).call(
        const Producto(
          codigoBarras: ' 775001 ',
          nombre: '  Inca Kola 500ml ',
          precioVenta: 3.5,
        ),
      );

      expect(creado.id, 1);
      expect(creado.codigoBarras, '775001');
      expect(creado.nombre, 'Inca Kola 500ml');
    });

    test('crear rechaza código vacío, nombre vacío y precio negativo', () {
      final crear = CrearProducto(repo);

      expect(
        () => crear.call(
          const Producto(
            codigoBarras: '   ',
            nombre: 'X',
            precioVenta: 1,
          ),
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => crear.call(
          const Producto(
            codigoBarras: '001',
            nombre: ' ',
            precioVenta: 1,
          ),
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => crear.call(
          const Producto(
            codigoBarras: '001',
            nombre: 'X',
            precioVenta: -1,
          ),
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('actualizar sin id es rechazado', () {
      expect(
        () => ActualizarProducto(repo).call(
          const Producto(
            codigoBarras: '001',
            nombre: 'X',
            precioVenta: 1,
          ),
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('buscar por nombre/código case-insensitive y query vacía', () async {
      final crear = CrearProducto(repo);
      await crear.call(
        const Producto(
          codigoBarras: '775001',
          nombre: 'Inca Kola 500ml',
          precioVenta: 3.5,
        ),
      );
      await crear.call(
        const Producto(
          codigoBarras: '775002',
          nombre: 'Coca Cola 1L',
          precioVenta: 7,
        ),
      );
      await crear.call(
        const Producto(
          codigoBarras: '775003',
          nombre: 'Producto inactivo',
          precioVenta: 1,
          activo: false,
        ),
      );

      final buscar = BuscarProductos(repo);
      expect((await buscar.call('inca')).map((p) => p.nombre), [
        'Inca Kola 500ml',
      ]);
      expect((await buscar.call('775002')).single.nombre, 'Coca Cola 1L');
      // Query vacía = listar solo activos.
      expect(await buscar.call('  '), hasLength(2));
      expect(
        await ListarProductos(repo).call(soloActivos: false),
        hasLength(3),
      );
    });
  });

  group('datasource Drift en memoria + repo impl', () {
    late app_db.AppDatabase db;
    late ProductoRepository repo;

    setUp(() {
      db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
      repo = ProductoRepositoryImpl(ProductoLocalDatasource(db));
    });

    tearDown(() async {
      await db.close();
    });

    test('crear, buscar por código/nombre, obtenerPorCodigo y actualizar',
        () async {
        final creado = await CrearProducto(repo).call(
          const Producto(
            codigoBarras: '775100',
            nombre: 'Fanta 500ml',
            precioCosto: 2,
            precioVenta: 3.5,
            stockActual: 10,
            stockMinimo: 2,
          ),
        );

        expect(creado.id, isNotNull);
        expect(creado.stockBajo, isFalse);

        final porCodigo = await repo.obtenerPorCodigo('775100');
        expect(porCodigo?.nombre, 'Fanta 500ml');

        final porTexto = await BuscarProductos(repo).call('fanta');
        expect(porTexto.single.codigoBarras, '775100');

        final actualizado = await ActualizarProducto(repo).call(
          creado.copyWith(precioVenta: 4, stockActual: 1),
        );
        expect(actualizado.precioVenta, 4);
        expect(actualizado.version, creado.version + 1);
        expect(actualizado.stockBajo, isTrue);
      });
  });
}
