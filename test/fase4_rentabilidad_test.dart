import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/inventory/data/datasources/proveedor_local_datasource.dart';
import 'package:fluxo_go/features/reports/data/datasources/reporte_local_datasource.dart';

void main() {
  final hoy = DateTime.now();
  final desde = DateTime(hoy.year, hoy.month, hoy.day);
  final hasta = DateTime(hoy.year, hoy.month, hoy.day, 23, 59, 59);

  /// Semilla: venta de 2×5=10 con costo unitario parametrizable.
  Future<app_db.AppDatabase> sembrarVentaConCosto({
    required double costoUnitario,
  }) async {
    final db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
    final usuarioId = await db
        .into(db.usuarios)
        .insert(
          app_db.UsuariosCompanion(
            username: const Value('admin'),
            rol: const Value('admin'),
            pinHash: const Value('x'),
          ),
        );
    final cajaId = await db
        .into(db.cajas)
        .insert(
          app_db.CajasCompanion(
            nombre: const Value('Caja 1'),
            usuarioId: Value(usuarioId),
          ),
        );
    final productoId = await db
        .into(db.productos)
        .insert(
          app_db.ProductosCompanion(
            codigoBarras: const Value('p1'),
            nombre: const Value('Arroz'),
            precioVenta: const Value(5),
          ),
        );
    final ventaId = await db
        .into(db.ventas)
        .insert(
          app_db.VentasCompanion(
            folio: const Value('F-1'),
            tipo: const Value('venta'),
            cajaId: Value(cajaId),
            usuarioId: Value(usuarioId),
            metodoPago: const Value('efectivo'),
            total: const Value(10),
            subtotal: const Value(10),
          ),
        );
    await db
        .into(db.itemsVenta)
        .insert(
          app_db.ItemsVentaCompanion(
            ventaId: Value(ventaId),
            productoId: Value(productoId),
            codigoBarrasSnapshot: const Value('p1'),
            nombreSnapshot: const Value('Arroz'),
            precioUnitario: const Value(5),
            cantidad: const Value(2),
            subtotal: const Value(10),
            costoUnitario: Value(costoUnitario),
          ),
        );
    await db
        .into(db.pagosVenta)
        .insert(
          app_db.PagosVentaCompanion(
            ventaId: Value(ventaId),
            metodoCodigo: const Value('efectivo'),
            monto: const Value(10),
          ),
        );
    return db;
  }

  group('Rentabilidad (Fase 4.1)', () {
    test('COGS, utilidad bruta, gastos y ganancia neta', () async {
      final db = await sembrarVentaConCosto(costoUnitario: 3);
      addTearDown(db.close);
      final cajaId = await (db.select(
        db.cajas,
      )..limit(1)).getSingle().then((c) => c.id);
      await db
          .into(db.gastosCaja)
          .insert(
            app_db.GastosCajaCompanion(
              turnoCajaId: Value(cajaId),
              monto: const Value(1.5),
              concepto: const Value('Pasajes al mayorista'),
            ),
          );

      final r = await ReporteLocalDatasource(db)
          .resumenDia(desde: desde, hasta: hasta);
      expect(r.numVentas, 1);
      expect(r.totalVentas, 10);
      expect(r.costoMercaderia, 6); // 2 × 3
      expect(r.utilidadBruta, 4);
      expect(r.totalGastos, 1.5);
      expect(r.gananciaNeta, 2.5);
      expect(r.topProductos.single.margen, 4);

      // Series para gráficos (Fase 4.4).
      final ds = ReporteLocalDatasource(db);
      final porDia = await ds.totalesPorDia(desde, hasta);
      final clave =
          '${hoy.year}-${hoy.month.toString().padLeft(2, '0')}-'
          '${hoy.day.toString().padLeft(2, '0')}';
      expect(porDia[clave], 10);
      final porHora = await ds.ventasPorHora(desde, hasta);
      expect(porHora[hoy.hour], 10);
      expect(porHora.fold<double>(0, (a, b) => a + b), 10);
      expect(r.numAnuladas, 0);
    });

    test('ítem histórico sin costo: COGS 0 y utilidad = ventas', () async {
      final db = await sembrarVentaConCosto(costoUnitario: 0);
      addTearDown(db.close);
      final r = await ReporteLocalDatasource(db)
          .resumenDia(desde: desde, hasta: hasta);
      expect(r.costoMercaderia, 0);
      expect(r.utilidadBruta, 10);
      expect(r.gananciaNeta, 10);
      expect(r.topProductos.single.costoTotal, 0);
    });
  });

  group('Proveedores (Fase 4.2)', () {
    test('crear, listar y actualizar', () async {
      final db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ds = ProveedorLocalDatasource(db);
      final p = await ds.crear(
        nombre: 'Distribuidora El Sur',
        telefono: '987654321',
      );
      expect(p.id, isNotNull);
      expect(p.nombre, 'Distribuidora El Sur');
      await ds.crear(nombre: 'Otro');
      final lista = await ds.listar();
      expect(lista, hasLength(2));
      expect(lista.first.nombre, 'Distribuidora El Sur'); // alfabético
      await ds.actualizar(p.id!, nombre: 'El Sur SAC');
      final actualizado = (await ds.listar()).firstWhere((x) => x.id == p.id);
      expect(actualizado.nombre, 'El Sur SAC');
    });
  });
}
