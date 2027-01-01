import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/backup/data/services/datos_exchange_service.dart';
import 'package:fluxo_go/features/products/data/datasources/producto_local_datasource.dart';
import 'package:fluxo_go/features/products/domain/entities/producto.dart';
import 'package:fluxo_go/features/sales/data/datasources/carrito_pausado_datasource.dart';
import 'package:fluxo_go/features/sales/domain/entities/carrito_pausado.dart';

void main() {
  group('CSV propio', () {
    test('parsea comillas, comas internas y saltos CRLF', () {
      final filas = DatosExchangeService.parseCsv(
        'nombre,codigo_barras,precio_venta\r\n'
        '"Arroz, premium",123,4.50\r\n'
        '"Dijo ""hola""",456,1.25\n',
      );
      expect(filas, hasLength(3));
      expect(filas[1], ['Arroz, premium', '123', '4.50']);
      expect(filas[2][0], 'Dijo "hola"');
    });

    test('escribe escapando comas y comillas', () {
      final texto = DatosExchangeService.csvTexto([
        ['a', 'b,c'],
        ['d"e', 2],
      ]);
      final releido = DatosExchangeService.parseCsv(texto);
      expect(releido[0], ['a', 'b,c']);
      expect(releido[1], ['d"e', '2']);
    });

    test('cantidad formatea decimales sin ceros sobrantes', () {
      expect(CurrencyUtils.cantidad(2), '2');
      expect(CurrencyUtils.cantidad(1.5), '1.5');
      expect(CurrencyUtils.cantidad(1.25), '1.25');
      expect(CurrencyUtils.cantidad(0.5), '0.5');
    });
  });

  group('Importación de productos', () {
    late app_db.AppDatabase db;
    late DatosExchangeService servicio;
    late Directory tmp;

    setUp(() {
      db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
      servicio = DatosExchangeService(db);
      tmp = Directory.systemTemp.createTempSync('fluxo_fase3_');
    });

    tearDown(() async {
      await db.close();
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    test(
      'previsualiza nuevos/actualizar/errores y aplica sin duplicar',
      () async {
        final ds = ProductoLocalDatasource(db);
        await ds.crear(
          const Producto(
            codigoBarras: '111',
            nombre: 'Arroz',
            precioVenta: 4,
            stockActual: 5,
          ),
        );
        final csv = File('${tmp.path}/productos.csv')
          ..writeAsStringSync(
            'nombre,codigo_barras,precio_venta,costo_compra,stock,stock_minimo,'
            'unidad_medida,permite_decimales,categoria\n'
            'Arroz,111,4.75,3.5,7.5,2,kg,si,Granel\n'
            'Queso fresco,222,12,9,1.5,0.5,kg,sí,Lácteos\n'
            ',333,1,1,1,0,und,no,\n',
          );
        final preview = await servicio.leerArchivoProductos(csv.path);
        expect(preview.validos, hasLength(2));
        expect(preview.nuevos, 1);
        expect(preview.actualizar, 1);
        expect(preview.errores, hasLength(1));
        expect(preview.errores.single.fila, 4);

        final resumen = await servicio.importarProductos(preview.validos);
        expect(resumen.nuevos, 1);
        expect(resumen.actualizados, 1);
        expect(resumen.categoriasCreadas, 2);

        final arroz = await ds.obtenerPorCodigo('111');
        expect(arroz!.precioVenta, 4.75);
        expect(arroz.stockActual, 7.5);
        expect(arroz.permiteDecimales, isTrue);
        expect(arroz.unidadMedida, 'kg');
        final queso = await ds.obtenerPorCodigo('222');
        expect(queso!.stockActual, 1.5);
        expect(queso.stockMinimo, 0.5);

        // Segunda importación: todo actualiza, nada se duplica.
        final resumen2 = await servicio.importarProductos(preview.validos);
        expect(resumen2.nuevos, 0);
        expect(resumen2.actualizados, 2);
        expect(await ds.listar(), hasLength(2));
      },
    );

    test('roundtrip XLSX: escribe y vuelve a leer', () async {
      final bytes = DatosExchangeService.xlsxBytes([
        ['nombre', 'codigo_barras', 'precio_venta', 'stock'],
        ['Leche', '999', 3.5, 2],
      ], 'productos');
      expect(bytes, isNotEmpty);
      final ruta = '${tmp.path}/productos.xlsx';
      File(ruta).writeAsBytesSync(bytes);
      final preview = await servicio.leerArchivoProductos(ruta);
      expect(preview.validos, hasLength(1));
      expect(preview.validos.single.nombre, 'Leche');
      expect(preview.validos.single.precioVenta, 3.5);
    });
  });

  group('Carritos pausados', () {
    test('guardar, listar con decimales y eliminar', () async {
      final db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ds = CarritoPausadoDatasource(db);
      final id = await ds.guardar(
        etiqueta: 'Mesa 2',
        items: const [
          CarritoPausadoItem(productoId: 7, cantidad: 1.5),
          CarritoPausadoItem(productoId: 9, cantidad: 2),
        ],
      );
      final lista = await ds.listar();
      expect(lista, hasLength(1));
      expect(lista.single.id, id);
      expect(lista.single.etiqueta, 'Mesa 2');
      expect(lista.single.items.first.cantidad, 1.5);
      expect(lista.single.items.last.cantidad, 2.0);
      await ds.eliminar(id);
      expect(await ds.listar(), isEmpty);
    });
  });
}
