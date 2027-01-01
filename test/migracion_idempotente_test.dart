import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;

/// Reproducción del bug "duplicate column name: grupo" (01-ene-2027):
/// una instalación cuyo esquema YA está adelantado (todas las columnas
/// y tablas nuevas presentes, como las que crean los builds de
/// desarrollo vía `createAll`) pero con `PRAGMA user_version` viejo
/// re-abre y re-ejecuta las migraciones. Con migraciones idempotentes
/// (PRAGMA table_info / sqlite_master antes de cada ALTER/CREATE), el
/// upgrade es un no-op por objeto: abre sin error y conserva los datos.
void main() {
  test('esquema v7 completo con user_version 3 re-abre sin error', () async {
    final dir = await Directory.systemTemp.createTemp('fluxo_mig_idem');
    final archivo = File('${dir.path}/fluxo_go.db');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    // 1) BD nueva: onCreate crea el esquema v7 COMPLETO + datos.
    var db = app_db.AppDatabase.forTesting(NativeDatabase(archivo));
    await db
        .into(db.productos)
        .insert(
          const app_db.ProductosCompanion(
            codigoBarras: Value('p1'),
            nombre: Value('Arroz'),
            precioVenta: Value(5),
          ),
        );
    await db
        .into(db.metodosPago)
        .insert(
          const app_db.MetodosPagoCompanion(
            codigo: Value('efectivo'),
            nombre: Value('Efectivo'),
          ),
        );
    // Reversión del versionado (el escenario del bug): el esquema queda
    // adelantado pero drift cree que la BD está en v3.
    await db.customStatement('PRAGMA user_version = 3');
    await db.close();

    // 2) Reapertura: onUpgrade(3 → 7) corre sobre un esquema que ya
    //    tiene todo. Antes del fix: "duplicate column name: grupo".
    db = app_db.AppDatabase.forTesting(NativeDatabase(archivo));
    addTearDown(db.close);

    // Los datos sobrevivieron intactos…
    final productos = await db.select(db.productos).get();
    expect(productos, hasLength(1));
    expect(productos.single.nombre, 'Arroz');
    final metodos = await db.select(db.metodosPago).get();
    expect(metodos.single.codigo, 'efectivo');
    expect(metodos.single.grupo, 'otro'); // default de la columna

    // …y la escritura sigue funcionando (camino INSERT con triggers).
    await db
        .into(db.metodosPago)
        .insert(
          const app_db.MetodosPagoCompanion(
            codigo: Value('yape'),
            nombre: Value('Yape'),
          ),
        );
    expect(await db.select(db.metodosPago).get(), hasLength(2));

    // La cola de sync existe y quedó operativa (triggers IF NOT EXISTS).
    final cola = await db.select(db.syncQueue).get();
    expect(cola, isNotEmpty); // los inserts locales encolaron
  });

  test(
    'productos v1 (sin columnas v5/v6) migra con alterTable intacto',
    () async {
      final dir = await Directory.systemTemp.createTemp('fluxo_mig_v1');
      final archivo = File('${dir.path}/fluxo_go.db');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      // 1) BD v7 completa; se sustituye `productos` por una tabla con la
      //    forma EXACTA del esquema v1 (git 6574066: 'unidad', sin
      //    permite_decimales/es_favorito/proveedor_id/...) con una fila,
      //    y se baja user_version a 4 para forzar el bloque v5.
      var db = app_db.AppDatabase.forTesting(NativeDatabase(archivo));
      await db.customStatement('DROP TABLE productos');
      await db.customStatement('''
      CREATE TABLE productos (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        codigo_barras TEXT NOT NULL UNIQUE,
        nombre TEXT NOT NULL,
        descripcion TEXT,
        precio_costo REAL NOT NULL DEFAULT 0,
        precio_venta REAL NOT NULL DEFAULT 0,
        stock_actual INTEGER NOT NULL DEFAULT 0,
        stock_minimo INTEGER NOT NULL DEFAULT 0,
        categoria_id INTEGER REFERENCES categorias,
        unidad TEXT NOT NULL DEFAULT 'und',
        activo INTEGER NOT NULL DEFAULT 1,
        version INTEGER NOT NULL DEFAULT 1,
        created_at DATETIME NOT NULL,
        updated_at DATETIME NOT NULL
      )
    ''');
      await db.customStatement(
        "INSERT INTO productos (id, codigo_barras, nombre, precio_costo, "
        'precio_venta, stock_actual, stock_minimo, unidad, activo, version, '
        'created_at, updated_at) VALUES '
        "(1, 'p1', 'Arroz', 3, 5, 10, 2, 'und', 1, 1, 1767225600000, "
        '1767225600000)',
      );
      await db.customStatement('PRAGMA user_version = 4');
      await db.close();

      // 2) Reapertura: el bloque v5 renombra unidad→unidad_medida,
      //    completa las columnas post-v1 y reconstruye la tabla. Antes
      //    del fix: 'no such column: "permite_decimales"' en el
      //    INSERT..SELECT de drift.
      db = app_db.AppDatabase.forTesting(NativeDatabase(archivo));
      addTearDown(db.close);

      final filas = await db.select(db.productos).get();
      expect(filas, hasLength(1));
      expect(filas.single.nombre, 'Arroz');
      expect(filas.single.unidadMedida, 'und'); // rename conservó el dato
      expect(filas.single.stockActual, 10);
      expect(filas.single.precioVenta, 5);
      expect(filas.single.permiteDecimales, isFalse); // default de la nueva
      expect(filas.single.esFavorito, isFalse);
      expect(filas.single.proveedorId, isNull); // nullable → NULL
      expect(filas.single.controlaVencimiento, isFalse);
      expect(filas.single.fechaVencimiento, isNull);

      // La fila sigue siendo consultable/escribible por drift (esquema
      // final completo) y los triggers de sync de la tabla siguen vivos.
      await db
          .into(db.productos)
          .insert(
            const app_db.ProductosCompanion(
              codigoBarras: Value('p2'),
              nombre: Value('Frijol'),
              precioVenta: Value(3),
            ),
          );
      expect(await db.select(db.productos).get(), hasLength(2));
      final cola = await db.select(db.syncQueue).get();
      expect(cola.any((q) => q.tabla == 'productos'), isTrue);
    },
  );

  test(
    'BD parcial sin proveedores/ai_messages (user_version 3) se completa',
    () async {
      final dir = await Directory.systemTemp.createTemp('fluxo_mig_parcial');
      final archivo = File('${dir.path}/fluxo_go.db');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      // 1) Esquema v7 completo + datos; luego se deja en estado PARCIAL:
      //    faltan `proveedores` y `ai_messages` (instalaciones reales que
      //    nunca completaron los bloques v6/v7).
      var db = app_db.AppDatabase.forTesting(NativeDatabase(archivo));
      await db
          .into(db.productos)
          .insert(
            const app_db.ProductosCompanion(
              codigoBarras: Value('p1'),
              nombre: Value('Arroz'),
              precioVenta: Value(5),
            ),
          );
      await db.customStatement('DROP TABLE IF EXISTS proveedores');
      await db.customStatement('DROP TABLE IF EXISTS ai_messages');
      await db.customStatement('PRAGMA user_version = 3');
      await db.close();

      // 2) Reapertura: el bloque v4 NO debe estallar con
      //    "no such table: main.proveedores" al instalar ux_sync_* (el
      //    fix filtra por sqlite_master); v6 recrea proveedores y v7
      //    recrea ai_messages.
      db = app_db.AppDatabase.forTesting(NativeDatabase(archivo));
      addTearDown(db.close);

      expect(await db.select(db.productos).get(), hasLength(1));

      // Proveedores recreada y operativa (insert + trigger de sync).
      await db
          .into(db.proveedores)
          .insert(
            const app_db.ProveedoresCompanion(
              nombre: Value('Distribuidora El Sur'),
            ),
          );
      expect(await db.select(db.proveedores).get(), hasLength(1));

      // ai_messages recreada y operativa.
      await db
          .into(db.aiMessages)
          .insert(
            const app_db.AiMessagesCompanion(
              role: Value('user'),
              content: Value('hola'),
            ),
          );
      expect(await db.select(db.aiMessages).get(), hasLength(1));

      // El insert en proveedores encoló (triggers reinstalados en v6).
      final cola = await db.select(db.syncQueue).get();
      expect(cola.any((q) => q.tabla == 'proveedores'), isTrue);
    },
  );

  test(
    'beforeOpen reinstala triggers/índices de sync faltantes al abrir',
    () async {
      final dir = await Directory.systemTemp.createTemp('fluxo_mig_reparo');
      final archivo = File('${dir.path}/fluxo_go.db');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      // BD sana en v7; se desinstalan a la fuerza un trigger y su índice.
      var db = app_db.AppDatabase.forTesting(NativeDatabase(archivo));
      await db.customStatement('DROP TRIGGER IF EXISTS trg_sync_productos_ins');
      await db.customStatement(
        'DROP INDEX IF EXISTS ux_sync_productos_remote_id',
      );
      await db.close();

      // Reapertura con versión 7 (sin migración pendiente): beforeOpen
      // repara el esquema de sync.
      db = app_db.AppDatabase.forTesting(NativeDatabase(archivo));
      addTearDown(db.close);

      final idx = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            "AND name = 'ux_sync_productos_remote_id'",
          )
          .get();
      expect(idx, isNotEmpty);

      // Trigger reinstalado: un insert local encola de nuevo.
      await db
          .into(db.productos)
          .insert(
            const app_db.ProductosCompanion(
              codigoBarras: Value('p2'),
              nombre: Value('Frijol'),
              precioVenta: Value(3),
            ),
          );
      final cola = await db.select(db.syncQueue).get();
      expect(cola.any((q) => q.tabla == 'productos'), isTrue);
    },
  );
}
