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
}
