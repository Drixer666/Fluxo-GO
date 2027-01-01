// La importación de drift es OBLIGATORIA aunque no se usen sus nombres
// directamente: `isBiggerOrEqualValue`/`isSmallerOrEqualValue` son
// extensiones de drift y solo son visibles con el import (mismo motivo
// por el que venta_local_datasource.dart lo incluye).
import 'package:drift/drift.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/database/app_database.dart' as db;

import '../../domain/entities/producto_mas_vendido.dart';
import '../../domain/entities/resumen_caja_dia.dart';
import '../../domain/entities/resumen_dia.dart';

/// Agregaciones de reportes sobre Drift (solo lectura).
///
/// Convenciones heredadas del corte de caja (`cerrar()`):
/// - Los totales por método se agrupan desde `pagos_venta` de las
///   ventas **vigentes** del período; una venta mixto aporta a cada
///   método real y el total "mixto" es informativo (se superpone).
/// - El efectivo de cada caja se toma de los pagos
///   `metodoCodigo == 'efectivo'` de sus ventas vigentes.
///
/// Las ventas anuladas NO cuentan en totales, top de productos,
/// fiados ni comparativa de caja; solo se reportan como contador.
/// Los avisos de stock negativo son informativos (no bloqueantes).
class ReporteLocalDatasource {
  final db.AppDatabase _database;

  ReporteLocalDatasource(this._database);

  static const int _topN = 10;

  Future<ResumenDia> resumenDia({
    required DateTime desde,
    required DateTime hasta,
  }) async {
    // --- 1. Ventas del período (vigentes y anuladas) ---
    // Patrón de sentencia, igual que listarVentasResumen (Paso 11).
    final queryVentas = _database.select(_database.ventas);
    queryVentas.where((t) => t.fecha.isBiggerOrEqualValue(desde));
    queryVentas.where((t) => t.fecha.isSmallerOrEqualValue(hasta));
    final ventas = await queryVentas.get();

    final vigentes = ventas.where((v) => v.estado != 'anulada').toList();
    final anuladas = ventas.where((v) => v.estado == 'anulada').toList();
    final vigentesIds = vigentes.map((v) => v.id).toList();

    final numVentas = vigentes.length;
    final totalVentas = vigentes.fold<double>(0, (acc, v) => acc + v.total);
    final numAnuladas = anuladas.length;
    final totalAnulado = anuladas.fold<double>(0, (acc, v) => acc + v.total);

    // --- 2. Pagos de ventas vigentes → totales por método ---
    final pagos = vigentesIds.isEmpty
        ? const []
        : await (_database.select(
            _database.pagosVenta,
          )..where((t) => t.ventaId.isIn(vigentesIds))).get();

    final sumaPorMetodo = <String, double>{};
    for (final pago in pagos) {
      sumaPorMetodo.update(
        pago.metodoCodigo,
        (acc) => acc + pago.monto,
        ifAbsent: () => pago.monto,
      );
    }
    final totalesPorMetodo = ResumenDia.metodosCanonicos
        .map((m) => MetodoTotal(codigo: m, monto: sumaPorMetodo[m] ?? 0))
        .toList();

    // Mixto informativo: pagos de ventas con metodoPago == 'mixto'
    // (misma convención que el corte).
    final idsMixtos = vigentes
        .where((v) => v.metodoPago == 'mixto')
        .map((v) => v.id)
        .toSet();
    final totalMixtoInformativo = pagos
        .where((p) => idsMixtos.contains(p.ventaId))
        .fold<double>(0, (acc, p) => acc + p.monto);

    // --- 3. Ítems de ventas vigentes → top + stock negativo ---
    final items = vigentesIds.isEmpty
        ? const []
        : await (_database.select(
            _database.itemsVenta,
          )..where((t) => t.ventaId.isIn(vigentesIds))).get();

    final cantidadPorProducto = <int, double>{};
    final totalPorProducto = <int, double>{};
    final costoPorProducto = <int, double>{};
    var costoMercaderia = 0.0;
    final nombrePorProducto = <int, String>{};
    final nombresStockNegativo = <String>{};
    var avisosStockNegativo = 0;

    for (final item in items) {
      // `item` viene de una rama `const []` (dynamic): el cast explícito
      // evita que `int + dynamic` se infiera como `num`.
      final cant = (item.cantidad as num).toDouble();
      cantidadPorProducto.update(
        item.productoId,
        (a) => a + cant,
        ifAbsent: () => cant,
      );
      totalPorProducto.update(
        item.productoId,
        (a) => a + item.subtotal,
        ifAbsent: () => item.subtotal,
      );
      final costoItem = cant * ((item.costoUnitario as num?)?.toDouble() ?? 0);
      costoPorProducto.update(
        item.productoId,
        (a) => a + costoItem,
        ifAbsent: () => costoItem,
      );
      costoMercaderia += costoItem;
      nombrePorProducto.putIfAbsent(item.productoId, () => item.nombreSnapshot);
      if (item.stockNegativo) {
        avisosStockNegativo++;
        nombresStockNegativo.add(item.nombreSnapshot);
      }
    }

    final idsOrdenados = cantidadPorProducto.keys.toList()
      ..sort((a, b) {
        final cmp = cantidadPorProducto[b]!.compareTo(cantidadPorProducto[a]!);
        if (cmp != 0) return cmp;
        return totalPorProducto[b]!.compareTo(totalPorProducto[a]!);
      });
    final topProductos = idsOrdenados
        .take(_topN)
        .map(
          (id) => ProductoMasVendido(
            productoId: id,
            nombre: nombrePorProducto[id]!,
            cantidad: cantidadPorProducto[id]!,
            total: totalPorProducto[id]!,
            costoTotal: costoPorProducto[id] ?? 0,
          ),
        )
        .toList();

    // --- 4. Traza de fiados del día (ventas vigentes tipo fiado) ---
    final fiadosVentas = vigentes.where((v) => v.tipo == 'fiado').toList();
    final numFiados = fiadosVentas.length;
    final totalFiado = fiadosVentas.fold<double>(0, (acc, v) => acc + v.total);

    var saldoPendienteFiados = 0.0;
    if (fiadosVentas.isNotEmpty) {
      final fiadoVentaIds = fiadosVentas.map((v) => v.id).toList();
      final fiados = await (_database.select(
        _database.fiadosCreditos,
      )..where((t) => t.ventaId.isIn(fiadoVentaIds))).get();
      saldoPendienteFiados = fiados.fold<double>(0, (acc, f) => acc + f.saldo);
    }

    // --- 5. Cajas del día + comparativa (efectivo sin anuladas) ---
    // `fechaApertura` es nullable y la tabla es pequeña: se trae todo
    // y se filtra en Dart (evita comparar columnas nullable en SQL).
    final todasCajas = await _database.select(_database.cajas).get();
    final cajas = todasCajas.where((c) {
      final fa = c.fechaApertura;
      return fa != null && !fa.isBefore(desde) && !fa.isAfter(hasta);
    }).toList();

    // ventaId -> cajaId (ventas vigentes) para atribuir pagos.
    final cajaPorVenta = <int, int>{for (final v in vigentes) v.id: v.cajaId};
    final efectivoPorCaja = <int, double>{};
    for (final pago in pagos) {
      if (pago.metodoCodigo != 'efectivo') continue;
      final cajaId = cajaPorVenta[pago.ventaId];
      if (cajaId != null) {
        efectivoPorCaja.update(
          cajaId,
          (a) => a + pago.monto,
          ifAbsent: () => pago.monto,
        );
      }
    }

    // Egresos del período (Fase 4.1): total general + efectivo por caja.
    final queryGastos = _database.select(_database.gastosCaja);
    queryGastos.where((t) => t.fecha.isBiggerOrEqualValue(desde));
    queryGastos.where((t) => t.fecha.isSmallerOrEqualValue(hasta));
    final gastosPeriodo = await queryGastos.get();
    final totalGastos = CurrencyUtils.round2(
      gastosPeriodo.fold<double>(0, (acc, g) => acc + g.monto),
    );
    final metodosTodos = await _database.select(_database.metodosPago).get();
    final idsEfectivo = <int>{
      for (final m in metodosTodos)
        if (m.codigo == 'efectivo' || m.grupo == 'efectivo') m.id,
    };
    final egresosEfectivoPorCaja = <int, double>{};
    for (final g in gastosPeriodo) {
      if (idsEfectivo.contains(g.metodoPagoId)) {
        egresosEfectivoPorCaja.update(
          g.turnoCajaId,
          (a) => a + g.monto,
          ifAbsent: () => g.monto,
        );
      }
    }

    final cajasResumen = <ResumenCajaDia>[];
    for (final caja in cajas) {
      final corte = await (_database.select(
        _database.corteCaja,
      )..where((t) => t.cajaId.equals(caja.id))).getSingleOrNull();

      final ventasEfectivo = efectivoPorCaja[caja.id] ?? 0;
      final egresosEfectivo = CurrencyUtils.round2(
        egresosEfectivoPorCaja[caja.id] ?? 0,
      );
      final saldoEsperado =
          caja.saldoInicial + ventasEfectivo - egresosEfectivo;

      cajasResumen.add(
        ResumenCajaDia(
          cajaId: caja.id,
          nombre: caja.nombre,
          estado: caja.estado,
          saldoInicial: caja.saldoInicial,
          ventasEfectivo: ventasEfectivo,
          saldoEsperado: saldoEsperado,
          totalGastosEfectivo: egresosEfectivo,
          saldoReal: corte?.saldoReal,
          // Diferencia recalculada sobre el esperado ajustado por
          // anulaciones (vista honesta del día; el corte histórico
          // conserva su propia diferencia).
          diferencia: corte != null ? corte.saldoReal - saldoEsperado : null,
          corteEstado: corte?.estado,
          fechaCierre: corte?.fecha,
        ),
      );
    }

    return ResumenDia(
      fecha: desde,
      numVentas: numVentas,
      totalVentas: totalVentas,
      numAnuladas: numAnuladas,
      totalAnulado: totalAnulado,
      totalesPorMetodo: totalesPorMetodo,
      totalMixtoInformativo: totalMixtoInformativo,
      topProductos: topProductos,
      avisosStockNegativo: avisosStockNegativo,
      productosStockNegativo: nombresStockNegativo.toList(),
      numFiados: numFiados,
      totalFiado: totalFiado,
      saldoPendienteFiados: saldoPendienteFiados,
      costoMercaderia: CurrencyUtils.round2(costoMercaderia),
      utilidadBruta: CurrencyUtils.round2(totalVentas - costoMercaderia),
      totalGastos: totalGastos,
      gananciaNeta: CurrencyUtils.round2(
        totalVentas - costoMercaderia - totalGastos,
      ),
      cajas: cajasResumen,
    );
  }

  /// Totales diarios de ventas vigentes en el rango [desde, hasta]
  /// (clave 'yyyy-MM-dd'). Base de los gráficos comparativos (Fase 4.4).
  Future<Map<String, double>> totalesPorDia(
    DateTime desde,
    DateTime hasta,
  ) async {
    final query = _database.select(_database.ventas);
    query.where((t) => t.fecha.isBiggerOrEqualValue(desde));
    query.where((t) => t.fecha.isSmallerOrEqualValue(hasta));
    final ventas = await query.get();
    final totales = <String, double>{};
    for (final v in ventas) {
      if (v.estado == 'anulada') continue;
      final clave =
          '${v.fecha.year}-${v.fecha.month.toString().padLeft(2, '0')}-${v.fecha.day.toString().padLeft(2, '0')}';
      totales.update(clave, (a) => a + v.total, ifAbsent: () => v.total);
    }
    return {
      for (final e in totales.entries) e.key: CurrencyUtils.round2(e.value),
    };
  }

  /// Ventas vigentes por hora del día en el rango (24 cubetas, Fase 4.4).
  Future<List<double>> ventasPorHora(DateTime desde, DateTime hasta) async {
    final query = _database.select(_database.ventas);
    query.where((t) => t.fecha.isBiggerOrEqualValue(desde));
    query.where((t) => t.fecha.isSmallerOrEqualValue(hasta));
    final ventas = await query.get();
    final porHora = List<double>.filled(24, 0);
    for (final v in ventas) {
      if (v.estado == 'anulada') continue;
      porHora[v.fecha.hour] += v.total;
    }
    return [for (final x in porHora) CurrencyUtils.round2(x)];
  }
}
