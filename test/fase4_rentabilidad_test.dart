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

  Future<app_db.AppDatabase> sembrarVentaConCosto({
    required double costoUnitario,
  }) async {
    final db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
    final usuarioId = await db
        .into(db.usuarios)
        .insert(
          const app_db.UsuariosCompanion.insert(
            username: 'admin',
            pinHash: 'x',
          ),
        );
    final cajaId = await db
        .into(db.cajas)
        .insert(
          app_db.CajasCompanion.insert(nombre: 'Caja 1', usuarioId: usuarioId),
        );
    final productoId = await db
        .into(db.productos)
        .insert(
          app_db.ProductosCompanion.insert(
            codigoBarras: 'p1',
            nombre: 'Arroz',
            precioVenta: 5,
          ),
        );
    final ventaId = await db
        .into(db.ventas)
        .insert(
          app_db.VentasCompanion.insert(
            folio: 'F-1',
            tipo: 'venta',
            cajaId: cajaId,
            usuarioId: usuarioId,
            metodoPago: 'efectivo',
            total: 10,
            subtotal: 10,
          ),
        );
    await db
        .into(db.itemsVenta)
        .insert(
          app_db.ItemsVentaCompanion.insert(
            ventaId: ventaId,
            productoId: productoId,
            codigoBarrasSnapshot: 'p1',
            nombreSnapshot: 'Arroz',
            precioUnitario: 5,
            cantidad: 2,
            subtotal: 10,
            costoUnitario: costoUnitario,
          ),
        );
    await db
        .into(db.pagosVenta)
        .insert(
          app_db.PagosVentaCompanion.insert(
            ventaId: ventaId,
            metodoCodigo: 'efectivo',
            monto: 10,
          ),
        );
    return db;
  }

  group('Rentabilidad (Fase 4.1)', () {
    test('COGS, utilidad bruta, gastos y ganancia neta', () async {
      final db = await sembrarVentaConCosto(costoUnitario: 3);
      addTearDown(db.close);
      final usuarioId = await (db.select(
        db.usuarios,
      )..limit(1)).getValue((u) => u.id);
      final cajaId = await (db.select(
        db.cajas,
      )..limit(1)).getValue((c) => c.id);
      await db
          .into(db.gastosCaja)
          .insert(
            app_db.GastosCajaCompanion.insert(
              turnoCajaId: cajaId,
              monto: 1.5,
              concepto: 'Pasajes al mayorista',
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
      // Sin venta anulada: el contador queda en 0.
      expect(r.numAnuladas, 0);
      expect(usuarioId, greaterThan(0));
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
      expect(lista.first.nombre, 'Distribuidora El Sur'); // orden alfabético
      await ds.actualizar(p.id!, nombre: 'El Sur SAC');
      final actualizado = (await ds.listar()).firstWhere((x) => x.id == p.id);
      expect(actualizado.nombre, 'El Sur SAC');
    });
  });
}
