// Import completo: las extensiones de drift (.like, .equals().not(),
// .isSmallerOrEqualValue, OrderingTerm…) necesitan estar en scope; un
// `show` parcial las ocultaba.
import 'package:drift/drift.dart';

import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/reports/data/datasources/reporte_local_datasource.dart';
import 'package:fluxo_go/features/reports/domain/entities/resumen_dia.dart';
import 'package:fluxo_go/features/settings/data/datasources/negocio_config_datasource.dart';

/// Contexto de datos del negocio para el Asistente IA (Fase 5).
///
/// STRICTAMENTE DE SOLO LECTURA: todas las operaciones son `select`.
/// Ninguna herramienta crea, modifica ni borra nada; el propio prompt del
/// sistema refuerza la política, y esta clase hace cumplir la otra mitad:
/// no existe camino de escritura aquí.
///
/// Dos modos de abastecer al modelo:
/// 1. **Tool calling**: [definicionesHerramientas] (8 funciones) +
///    [ejecutarHerramienta] para resolver cada llamada del modelo.
/// 2. **Snapshot estructurado**: [construirSnapshot] condensa el estado
///    clave del negocio en un JSON para los modelos que no soportan
///    tools (fallback decidido y recordado por modelo en
///    [AiAssistantConfigService]).
class BusinessDataContextService {
  BusinessDataContextService(this._database);

  final db.AppDatabase _database;

  ReporteLocalDatasource get _reportes => ReporteLocalDatasource(_database);

  // =========================================================================
  // Definiciones de herramientas (formato OpenAI function calling)
  // =========================================================================

  static const String _descFecha =
      "Fecha opcional 'YYYY-MM-DD' (por defecto, hoy).";

  /// Las 8 funciones de solo lectura expuestas al modelo.
  static List<Map<String, dynamic>> definicionesHerramientas() => [
    {
      'type': 'function',
      'function': {
        'name': 'resumen_ventas_hoy',
        'description':
            'Resumen de ventas de un día: número de ventas vigentes, '
            'total, desglose por método de pago, anuladas y fiados.',
        'parameters': {
          'type': 'object',
          'properties': {
            'fecha': {'type': 'string', 'description': _descFecha},
          },
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'rentabilidad_dia',
        'description':
            'Rentabilidad de un día: ventas brutas, costo de mercadería '
            '(COGS), utilidad bruta, gastos de caja y ganancia neta.',
        'parameters': {
          'type': 'object',
          'properties': {
            'fecha': {'type': 'string', 'description': _descFecha},
          },
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'buscar_productos',
        'description':
            'Busca productos por nombre o código de barras (coincidencia '
            'parcial). Devuelve stock, mínimos, precios, categoría, '
            'proveedor y vencimiento.',
        'parameters': {
          'type': 'object',
          'properties': {
            'consulta': {
              'type': 'string',
              'description': 'Texto a buscar en nombre o código.',
            },
            'limite': {
              'type': 'integer',
              'description': 'Máximo de resultados (por defecto 10).',
            },
          },
          'required': ['consulta'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'productos_bajo_minimo',
        'description':
            'Productos activos cuyo stock actual está en o por debajo del '
            'stock mínimo (lista de reposición), con cuánto falta.',
        'parameters': {
          'type': 'object',
          'properties': {
            'limite': {
              'type': 'integer',
              'description': 'Máximo de resultados (por defecto 30).',
            },
          },
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'vencimientos_proximos',
        'description':
            'Productos con control de vencimiento cuya fecha vence dentro '
            'de los próximos N días (incluye ya vencidos, con días '
            'negativos).',
        'parameters': {
          'type': 'object',
          'properties': {
            'dias': {
              'type': 'integer',
              'description': 'Ventana en días (por defecto 7).',
            },
          },
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'ventas_por_dia',
        'description':
            'Total de ventas (vigentes) por día para los últimos N días, '
            'más el total del período y el promedio diario.',
        'parameters': {
          'type': 'object',
          'properties': {
            'dias': {
              'type': 'integer',
              'description':
                  'Cantidad de días hacia atrás (por defecto 7, '
                  'máximo 90).',
            },
          },
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'productos_mas_vendidos',
        'description':
            'Productos más vendidos en un período (cantidad y total '
            'vendido, ventas vigentes).',
        'parameters': {
          'type': 'object',
          'properties': {
            'dias': {
              'type': 'integer',
              'description': 'Días hacia atrás (por defecto 7, máximo 90).',
            },
            'limite': {
              'type': 'integer',
              'description': 'Cuántos productos devolver (por defecto 10).',
            },
          },
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'estado_cajas_hoy',
        'description':
            'Estado de las cajas de un día: turnos con ventas en efectivo, '
            'gastos y saldo de fiados pendiente.',
        'parameters': {
          'type': 'object',
          'properties': {
            'fecha': {'type': 'string', 'description': _descFecha},
          },
        },
      },
    },
  ];

  /// Nombres de las 8 herramientas (para tests y verificación).
  static List<String> get nombresHerramientas => definicionesHerramientas()
      .map((d) => (d['function'] as Map<String, dynamic>)['name'] as String)
      .toList();

  // =========================================================================
  // Ejecución (solo lectura)
  // =========================================================================

  /// Resuelve una llamada del modelo. Nunca lanza: los errores se
  /// devuelven como `{'error': mensaje}` para que el modelo pueda
  /// explicárselos al dueño del negocio.
  Future<Map<String, dynamic>> ejecutarHerramienta(
    String nombre,
    Map<String, dynamic> argumentos,
  ) async {
    try {
      switch (nombre) {
        case 'resumen_ventas_hoy':
          return await _resumenVentas(_fechaDe(args: argumentos));
        case 'rentabilidad_dia':
          return await _rentabilidad(_fechaDe(args: argumentos));
        case 'buscar_productos':
          return await _buscarProductos(args: argumentos);
        case 'productos_bajo_minimo':
          return await _productosBajoMinimo(args: argumentos);
        case 'vencimientos_proximos':
          return await _vencimientos(args: argumentos);
        case 'ventas_por_dia':
          return await _ventasPorDia(args: argumentos);
        case 'productos_mas_vendidos':
          return await _productosMasVendidos(args: argumentos);
        case 'estado_cajas_hoy':
          return await _estadoCajas(_fechaDe(args: argumentos));
        default:
          return {'error': 'Herramienta desconocida: $nombre'};
      }
    } catch (e) {
      return {'error': 'No se pudo consultar el dato: $e'};
    }
  }

  Future<Map<String, dynamic>> _resumenVentas(DateTime dia) async {
    final r = await _resumenDelDia(dia);
    return {
      'fecha': _iso(dia),
      'numVentas': r.numVentas,
      'totalVentas': _r2(r.totalVentas),
      'porMetodo': {
        for (final m in r.totalesPorMetodo)
          if (m.monto > 0) m.codigo: _r2(m.monto),
      },
      'anuladas': {'num': r.numAnuladas, 'total': _r2(r.totalAnulado)},
      'fiados': {
        'num': r.numFiados,
        'total': _r2(r.totalFiado),
        'saldoPendiente': _r2(r.saldoPendienteFiados),
      },
    };
  }

  Future<Map<String, dynamic>> _rentabilidad(DateTime dia) async {
    final r = await _resumenDelDia(dia);
    return {
      'fecha': _iso(dia),
      'ventasBrutas': _r2(r.totalVentas),
      'costoMercaderia': _r2(r.costoMercaderia),
      'utilidadBruta': _r2(r.utilidadBruta),
      'gastos': _r2(r.totalGastos),
      'gananciaNeta': _r2(r.gananciaNeta),
    };
  }

  Future<Map<String, dynamic>> _estadoCajas(DateTime dia) async {
    final r = await _resumenDelDia(dia);
    return {
      'fecha': _iso(dia),
      'cajas': [
        for (final c in r.cajas)
          {
            'nombre': c.nombre,
            'estado': c.estado,
            'ventasEfectivo': _r2(c.ventasEfectivo),
            'saldoEsperado': _r2(c.saldoEsperado),
            'gastosEfectivo': _r2(c.totalGastosEfectivo),
            'tieneCorte': c.tieneCorte,
          },
      ],
      'gastosTotales': _r2(r.totalGastos),
      'saldoPendienteFiados': _r2(r.saldoPendienteFiados),
    };
  }

  Future<Map<String, dynamic>> _buscarProductos({
    required Map<String, dynamic> args,
  }) async {
    final consulta = (args['consulta'] as String?)?.trim() ?? '';
    if (consulta.isEmpty) {
      return {'error': 'Falta la consulta de búsqueda.'};
    }
    final limite = _entero(args['limite'], porDefecto: 10, min: 1, max: 50);
    final query = _database.select(_database.productos)
      ..where(
        (t) =>
            (t.codigoBarras.like('%$consulta%') |
                t.nombre.like('%$consulta%')) &
            t.activo.equals(true),
      )
      ..limit(limite)
      ..orderBy([(t) => OrderingTerm.asc(t.nombre)]);
    final rows = await query.get();
    final nombres = await _nombresRelacionados();
    return {
      'productos': [for (final p in rows) _mapaProducto(p, nombres)],
    };
  }

  Future<Map<String, dynamic>> _productosBajoMinimo({
    required Map<String, dynamic> args,
  }) async {
    final limite = _entero(args['limite'], porDefecto: 30, min: 1, max: 100);
    final rows =
        await (_database.select(_database.productos)
              ..where(
                (t) =>
                    t.activo.equals(true) &
                    t.stockActual.isSmallerOrEqual(t.stockMinimo),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.nombre)])
              ..limit(limite))
            .get();
    final nombres = await _nombresRelacionados();
    return {
      'cantidad': rows.length,
      'productos': [
        for (final p in rows)
          {
            ..._mapaProducto(p, nombres),
            'faltaParaMinimo': _r2(p.stockMinimo - p.stockActual),
          },
      ],
    };
  }

  Future<Map<String, dynamic>> _vencimientos({
    required Map<String, dynamic> args,
  }) async {
    final dias = _entero(args['dias'], porDefecto: 7, min: 1, max: 365);
    final hoy = _hoy();
    final limite = hoy.add(Duration(days: dias));
    // Sin cota inferior: los ya vencidos también entran (díasRestantes
    // negativos) — el dueño necesita ver la deuda de vencidos también.
    final rows =
        await (_database.select(_database.productos)
              ..where(
                (t) =>
                    t.activo.equals(true) &
                    t.controlaVencimiento.equals(true) &
                    t.fechaVencimiento.isSmallerOrEqualValue(limite),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.fechaVencimiento)]))
            .get();
    return {
      'ventanaDias': dias,
      'productos': [
        for (final p in rows)
          {
            'nombre': p.nombre,
            'codigoBarras': p.codigoBarras,
            'stock': _r2(p.stockActual),
            'unidadMedida': p.unidadMedida,
            'fechaVencimiento': _iso(p.fechaVencimiento!),
            'diasRestantes': p.fechaVencimiento!
                .difference(DateTime(hoy.year, hoy.month, hoy.day))
                .inDays,
          },
      ],
    };
  }

  Future<Map<String, dynamic>> _ventasPorDia({
    required Map<String, dynamic> args,
  }) async {
    final dias = _entero(args['dias'], porDefecto: 7, min: 1, max: 90);
    final hoy = _hoy();
    final fin = DateTime(hoy.year, hoy.month, hoy.day, 23, 59, 59);
    final inicio = hoy.subtract(Duration(days: dias - 1));
    final mapa = await _reportes.totalesPorDia(inicio, fin);
    final serie = <Map<String, dynamic>>[];
    var total = 0.0;
    for (var i = dias - 1; i >= 0; i--) {
      final d = hoy.subtract(Duration(days: i));
      final clave =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
      final v = mapa[clave] ?? 0;
      total += v;
      serie.add({'fecha': _iso(d), 'total': _r2(v)});
    }
    return {
      'dias': dias,
      'serie': serie,
      'totalPeriodo': _r2(total),
      'promedioDia': _r2(dias == 0 ? 0 : total / dias),
    };
  }

  Future<Map<String, dynamic>> _productosMasVendidos({
    required Map<String, dynamic> args,
  }) async {
    final dias = _entero(args['dias'], porDefecto: 7, min: 1, max: 90);
    final limite = _entero(args['limite'], porDefecto: 10, min: 1, max: 30);
    final hoy = _hoy();
    final fin = DateTime(hoy.year, hoy.month, hoy.day, 23, 59, 59);
    final inicio = hoy.subtract(Duration(days: dias - 1));

    final ventas =
        await (_database.select(_database.ventas)..where(
              (t) =>
                  t.fecha.isBiggerOrEqualValue(inicio) &
                  t.fecha.isSmallerOrEqualValue(fin) &
                  t.estado.equals('anulada').not(),
            ))
            .get();
    final ventasPorId = {for (final v in ventas) v.id: v};
    if (ventasPorId.isEmpty) {
      return {'dias': dias, 'productos': <Map<String, dynamic>>[]};
    }
    final items = await (_database.select(
      _database.itemsVenta,
    )..where((t) => t.ventaId.isIn(ventasPorId.keys))).get();

    final agregado = <int, Map<String, dynamic>>{};
    for (final item in items) {
      // ventaId/productoId son no-nullables en el esquema (FK obligatoria).
      final ventaId = item.ventaId;
      final productoId = item.productoId;
      if (!ventasPorId.containsKey(ventaId)) continue;
      final actual = agregado.putIfAbsent(productoId, () {
        final nombre = item.nombreSnapshot;
        return {'nombre': nombre, 'cantidad': 0.0, 'total': 0.0};
      });
      actual['cantidad'] = (actual['cantidad'] as double) + item.cantidad;
      actual['total'] = (actual['total'] as double) + item.subtotal;
    }
    final lista = agregado.values.toList()
      ..sort((a, b) => (b['total'] as double).compareTo(a['total'] as double));
    return {
      'dias': dias,
      'productos': [
        for (final p in lista.take(limite))
          {
            'nombre': p['nombre'],
            'cantidad': _r2(p['cantidad'] as double),
            'total': _r2(p['total'] as double),
          },
      ],
    };
  }

  // =========================================================================
  // Snapshot estructurado (fallback para modelos sin tools)
  // =========================================================================

  /// Condensa el estado clave del negocio en un JSON listo para inyectar
  /// como contexto. Solo lectura; se calcula en el turno.
  Future<Map<String, dynamic>> construirSnapshot() async {
    final hoy = _hoy();
    final r = await _resumenDelDia(hoy);
    final config = await NegocioConfigDatasource(_database).leer();

    final inicio7 = hoy.subtract(const Duration(days: 6));
    final totales7 = await _reportes.totalesPorDia(
      inicio7,
      DateTime(hoy.year, hoy.month, hoy.day, 23, 59, 59),
    );
    final total7 = totales7.values.fold<double>(0, (a, b) => a + b);

    final productos = await (_database.select(
      _database.productos,
    )..where((t) => t.activo.equals(true))).get();
    final bajoMinimo = productos
        .where((p) => p.stockActual <= p.stockMinimo)
        .toList();
    final porVencer =
        productos
            .where(
              (p) =>
                  p.controlaVencimiento &&
                  p.fechaVencimiento != null &&
                  !p.fechaVencimiento!.isBefore(
                    DateTime(hoy.year, hoy.month, hoy.day),
                  ) &&
                  p.fechaVencimiento!.isBefore(
                    DateTime(
                      hoy.year,
                      hoy.month,
                      hoy.day,
                    ).add(const Duration(days: 7)),
                  ),
            )
            .toList()
          ..sort((a, b) => a.fechaVencimiento!.compareTo(b.fechaVencimiento!));

    return {
      'negocio': config.nombre,
      'moneda': config.simboloMoneda,
      'hoy': {
        'numVentas': r.numVentas,
        'totalVentas': _r2(r.totalVentas),
        'porMetodo': {
          for (final m in r.totalesPorMetodo)
            if (m.monto > 0) m.codigo: _r2(m.monto),
        },
        'gananciaNeta': _r2(r.gananciaNeta),
      },
      'ultimos7Dias': {'total': _r2(total7), 'promedioDia': _r2(total7 / 7)},
      'topProductosHoy': [
        for (final p in r.topProductos.take(5))
          {'nombre': p.nombre, 'total': _r2(p.total)},
      ],
      'inventario': {
        'bajoMinimo': bajoMinimo.length,
        'nombresBajoMinimo': [for (final p in bajoMinimo.take(8)) p.nombre],
        'vencenEn7Dias': porVencer.length,
        'nombresPorVencer': [
          for (final p in porVencer.take(5))
            '${p.nombre} (${_iso(p.fechaVencimiento!)})',
        ],
      },
      'fiados': {'saldoPendiente': _r2(r.saldoPendienteFiados)},
    };
  }

  // =========================================================================
  // Helpers internos
  // =========================================================================

  Future<ResumenDia> _resumenDelDia(DateTime dia) => _reportes.resumenDia(
    desde: DateTime(dia.year, dia.month, dia.day),
    hasta: DateTime(dia.year, dia.month, dia.day, 23, 59, 59),
  );

  /// Mapas id→nombre de categorías y proveedores (una consulta cada uno).
  Future<({Map<int, String> categorias, Map<int, String> proveedores})>
  _nombresRelacionados() async {
    final categorias = await (_database.select(_database.categorias)).get();
    final proveedores = await (_database.select(_database.proveedores)).get();
    return (
      categorias: {for (final c in categorias) c.id: c.nombre},
      proveedores: {for (final p in proveedores) p.id: p.nombre},
    );
  }

  Map<String, dynamic> _mapaProducto(
    db.Producto row,
    ({Map<int, String> categorias, Map<int, String> proveedores}) nombres,
  ) {
    final catId = row.categoriaId;
    final provId = row.proveedorId;
    final fechaVen = row.fechaVencimiento;
    return {
      'nombre': row.nombre,
      'codigoBarras': row.codigoBarras,
      'stock': _r2(row.stockActual),
      'stockMinimo': _r2(row.stockMinimo),
      'unidadMedida': row.unidadMedida,
      'precioVenta': _r2(row.precioVenta),
      'precioCosto': _r2(row.precioCosto),
      'categoria': catId == null ? null : nombres.categorias[catId],
      'proveedor': provId == null ? null : nombres.proveedores[provId],
      if (row.controlaVencimiento && fechaVen != null)
        'fechaVencimiento': _iso(fechaVen),
    };
  }

  DateTime _hoy() {
    final ahora = DateTime.now();
    return DateTime(ahora.year, ahora.month, ahora.day);
  }

  /// Fecha 'YYYY-MM-DD' de los argumentos; inválida o ausente → hoy.
  DateTime _fechaDe({required Map<String, dynamic> args}) {
    final crudo = (args['fecha'] as String?)?.trim();
    if (crudo == null || crudo.isEmpty) return _hoy();
    final partes = crudo.split('-');
    if (partes.length != 3) return _hoy();
    final anio = int.tryParse(partes[0]);
    final mes = int.tryParse(partes[1]);
    final dia = int.tryParse(partes[2]);
    if (anio == null || mes == null || dia == null) return _hoy();
    if (mes < 1 || mes > 12 || dia < 1 || dia > 31) return _hoy();
    return DateTime(anio, mes, dia);
  }

  static int _entero(
    dynamic valor, {
    required int porDefecto,
    required int min,
    required int max,
  }) {
    final n = valor is int ? valor : int.tryParse('${valor ?? ''}');
    if (n == null) return porDefecto;
    if (n < min) return min;
    if (n > max) return max;
    return n;
  }

  static double _r2(double v) => double.parse(v.toStringAsFixed(2));

  static String _iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
