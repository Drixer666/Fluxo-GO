import 'dart:io';

import 'package:drift/drift.dart';
import 'package:excel/excel.dart' as xl;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/database/app_database.dart' as db;

/// Borrador de producto leído de un archivo (importación masiva, Fase 3.4).
class ProductoDraft {
  const ProductoDraft({
    required this.nombre,
    this.codigoBarras,
    this.precioVenta = 0,
    this.costoCompra = 0,
    this.stock = 0,
    this.stockMinimo = 0,
    this.unidadMedida = 'und',
    this.permiteDecimales = false,
    this.nombreCategoria,
  });

  final String nombre;
  final String? codigoBarras;
  final double precioVenta;
  final double costoCompra;
  final double stock;
  final double stockMinimo;
  final String unidadMedida;
  final bool permiteDecimales;
  final String? nombreCategoria;
}

/// Resultado de leer/previsualizar un archivo de productos.
class ImportPreview {
  const ImportPreview({
    required this.validos,
    required this.errores,
    required this.nuevos,
    required this.actualizar,
  });

  final List<ProductoDraft> validos;

  /// (fila 1-based en el archivo, motivo).
  final List<({int fila, String motivo})> errores;
  final int nuevos;
  final int actualizar;
}

/// Resultado de aplicar una importación.
class ImportResumen {
  const ImportResumen({
    required this.nuevos,
    required this.actualizados,
    required this.categoriasCreadas,
  });

  final int nuevos;
  final int actualizados;
  final int categoriasCreadas;
}

/// Importación/exportación de datos en CSV/XLSX (Fase 3.4).
///
/// CSV con parser/escritor propios (sin dependencias nuevas); XLSX con el
/// paquete `excel` 4.x (compatible con `archive ^3.6.0` del proyecto).
/// Los cambios de importación pasan por los triggers de `sync_queue`.
class DatosExchangeService {
  DatosExchangeService(this._database);

  final db.AppDatabase _database;

  // ===========================================================================
  // CSV (parser/escritor propios)
  // ===========================================================================

  /// Parsea CSV aceptando comillas, comillas escapadas («"») y saltos
  /// Windows/Unix dentro y fuera de campos citados.
  static List<List<String>> parseCsv(String contenido) {
    final filas = <List<String>>[];
    var fila = <String>[];
    final campo = StringBuffer();
    var enComillas = false;
    var i = 0;

    void cerrarCampo() {
      fila.add(campo.toString());
      campo.clear();
    }

    void cerrarFila() {
      cerrarCampo();
      filas.add(fila);
      fila = <String>[];
    }

    while (i < contenido.length) {
      final ch = contenido[i];
      if (enComillas) {
        if (ch == '"') {
          if (i + 1 < contenido.length && contenido[i + 1] == '"') {
            campo.write('"');
            i += 2;
          } else {
            enComillas = false;
            i++;
          }
        } else {
          campo.write(ch);
          i++;
        }
        continue;
      }
      if (ch == '"') {
        enComillas = true;
        i++;
      } else if (ch == ',') {
        cerrarCampo();
        i++;
      } else if (ch == '\r') {
        if (i + 1 < contenido.length && contenido[i + 1] == '\n') i++;
        cerrarFila();
        i++;
      } else if (ch == '\n') {
        cerrarFila();
        i++;
      } else {
        campo.write(ch);
        i++;
      }
    }
    if (campo.isNotEmpty || fila.isNotEmpty) cerrarFila();
    // Quitar filas totalmente vacías del final (salto de línea final).
    while (filas.isNotEmpty && filas.last.every((c) => c.trim().isEmpty)) {
      filas.removeLast();
    }
    return filas;
  }

  /// Serializa filas a CSV con entrecomillado cuando hace falta.
  static String csvTexto(List<List<Object?>> filas) {
    String celda(Object? v) {
      var s = v == null ? '' : '$v';
      if (s.contains(',') || s.contains('"') || s.contains('\n')) {
        s = '"${s.replaceAll('"', '""')}"';
      }
      return s;
    }

    return filas.map((f) => f.map(celda).join(',')).join('\r\n');
  }

  // ===========================================================================
  // Importación de productos
  // ===========================================================================

  static const Map<String, String> _aliasColumnas = {
    'nombre': 'nombre',
    'producto': 'nombre',
    'codigo_barras': 'codigoBarras',
    'codigo': 'codigoBarras',
    'codigobarras': 'codigoBarras',
    'precio_venta': 'precioVenta',
    'precio': 'precioVenta',
    'costo_compra': 'costoCompra',
    'costo': 'costoCompra',
    'stock': 'stock',
    'stock_actual': 'stock',
    'stock_minimo': 'stockMinimo',
    'unidad_medida': 'unidadMedida',
    'unidad': 'unidadMedida',
    'permite_decimales': 'permiteDecimales',
    'categoria': 'categoria',
  };

  static String _normalizarHeader(String h) {
    const mapa = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    var out = '';
    for (final ch in h.trim().toLowerCase().split('')) {
      out += mapa[ch] ?? ch;
    }
    return out.replaceAll(RegExp(r'\s+'), '_');
  }

  static double? _parseDoubleCelda(String texto) {
    final limpio = texto.trim().replaceAll(' ', '').replaceAll(',', '.');
    if (limpio.isEmpty) return null;
    return double.tryParse(limpio);
  }

  static bool _parseBoolCelda(String texto) {
    final v = texto.trim().toLowerCase();
    return v == '1' ||
        v == 'true' ||
        v == 'si' ||
        v == 'sí' ||
        v == 'verdadero';
  }

  /// Lee un .csv/.xlsx de productos y devuelve la previsualización con
  /// conteos (nuevos/actualizar) y errores por fila.
  Future<ImportPreview> leerArchivoProductos(String ruta) async {
    final ext = p.extension(ruta).toLowerCase();
    final List<List<String>> filas;
    if (ext == '.xlsx') {
      filas = await _leerXlsxPrimeraHoja(ruta);
    } else {
      filas = parseCsv(await File(ruta).readAsString());
    }
    if (filas.isEmpty) {
      return const ImportPreview(
        validos: [],
        errores: [(fila: 1, motivo: 'El archivo está vacío')],
        nuevos: 0,
        actualizar: 0,
      );
    }
    final indices = <String, int>{};
    for (var c = 0; c < filas.first.length; c++) {
      final clave = _aliasColumnas[_normalizarHeader(filas.first[c])];
      if (clave != null && !indices.containsKey(clave)) indices[clave] = c;
    }
    if (!indices.containsKey('nombre')) {
      return const ImportPreview(
        validos: [],
        errores: [(fila: 1, motivo: 'Falta la columna «nombre»')],
        nuevos: 0,
        actualizar: 0,
      );
    }
    String celda(List<String> fila, String clave) {
      final idx = indices[clave];
      if (idx == null || idx >= fila.length) return '';
      return fila[idx].trim();
    }

    final validos = <ProductoDraft>[];
    final errores = <({int fila, String motivo})>[];
    for (var i = 1; i < filas.length; i++) {
      final fila = filas[i];
      if (fila.every((c) => c.trim().isEmpty)) continue;
      final numeroFila = i + 1;
      final nombre = celda(fila, 'nombre');
      if (nombre.isEmpty) {
        errores.add((fila: numeroFila, motivo: 'Sin nombre'));
        continue;
      }
      final precio = _parseDoubleCelda(celda(fila, 'precioVenta')) ?? 0;
      final costo = _parseDoubleCelda(celda(fila, 'costoCompra')) ?? 0;
      final stock = _parseDoubleCelda(celda(fila, 'stock')) ?? 0;
      final stockMin = _parseDoubleCelda(celda(fila, 'stockMinimo')) ?? 0;
      if (precio < 0 || costo < 0 || stock < 0 || stockMin < 0) {
        errores.add((fila: numeroFila, motivo: 'Valores negativos no válidos'));
        continue;
      }
      final codigo = celda(fila, 'codigoBarras');
      validos.add(
        ProductoDraft(
          nombre: nombre,
          codigoBarras: codigo.isEmpty ? null : codigo,
          precioVenta: precio,
          costoCompra: costo,
          stock: stock,
          stockMinimo: stockMin,
          unidadMedida: celda(fila, 'unidadMedida').isEmpty
              ? 'und'
              : celda(fila, 'unidadMedida'),
          permiteDecimales: _parseBoolCelda(celda(fila, 'permiteDecimales')),
          nombreCategoria: celda(fila, 'categoria').isEmpty
              ? null
              : celda(fila, 'categoria'),
        ),
      );
    }

    var nuevos = 0;
    var actualizar = 0;
    for (final d in validos) {
      (await _buscarExistente(d) != null ? actualizar++ : nuevos++);
    }
    return ImportPreview(
      validos: validos,
      errores: errores,
      nuevos: nuevos,
      actualizar: actualizar,
    );
  }

  /// Aplica los borradores válidos: actualiza si coincide el código de
  /// barras (o el nombre si no hay código); si no, crea. Las categorías
  /// nombradas se crean si faltan. Devuelve el resumen.
  Future<ImportResumen> importarProductos(
    List<ProductoDraft> borradores,
  ) async {
    var nuevos = 0;
    var actualizados = 0;
    var categoriasCreadas = 0;
    final catPorNombre = <String, int>{
      for (final c in await _database.select(_database.categorias).get())
        c.nombre.toLowerCase(): c.id,
    };

    Future<int?> resolverCategoria(String? nombre) async {
      if (nombre == null || nombre.trim().isEmpty) return null;
      final clave = nombre.trim().toLowerCase();
      final existente = catPorNombre[clave];
      if (existente != null) return existente;
      final todas = await _database.select(_database.categorias).get();
      final orden = todas.fold<int>(0, (m, c) => c.orden > m ? c.orden : m) + 1;
      final id = await _database
          .into(_database.categorias)
          .insert(
            db.CategoriasCompanion(
              nombre: Value(nombre.trim()),
              orden: Value(orden),
            ),
          );
      catPorNombre[clave] = id;
      categoriasCreadas++;
      return id;
    }

    for (final d in borradores) {
      final categoriaId = await resolverCategoria(d.nombreCategoria);
      final existente = await _buscarExistente(d);
      if (existente != null) {
        await (_database.update(
          _database.productos,
        )..where((t) => t.id.equals(existente))).write(
          db.ProductosCompanion(
            nombre: Value(d.nombre),
            precioVenta: Value(d.precioVenta),
            precioCosto: Value(d.costoCompra),
            stockActual: Value(d.stock),
            stockMinimo: Value(d.stockMinimo),
            unidadMedida: Value(d.unidadMedida),
            permiteDecimales: Value(d.permiteDecimales),
            categoriaId: Value(categoriaId),
            updatedAt: Value(DateTime.now()),
          ),
        );
        actualizados++;
      } else {
        await _database
            .into(_database.productos)
            .insert(
              db.ProductosCompanion(
                codigoBarras: Value(await _codigoUnico(d)),
                nombre: Value(d.nombre),
                precioVenta: Value(d.precioVenta),
                precioCosto: Value(d.costoCompra),
                stockActual: Value(d.stock),
                stockMinimo: Value(d.stockMinimo),
                unidadMedida: Value(d.unidadMedida),
                permiteDecimales: Value(d.permiteDecimales),
                categoriaId: Value(categoriaId),
              ),
            );
        nuevos++;
      }
    }
    return ImportResumen(
      nuevos: nuevos,
      actualizados: actualizados,
      categoriasCreadas: categoriasCreadas,
    );
  }

  Future<int?> _buscarExistente(ProductoDraft d) async {
    final codigo = d.codigoBarras?.trim();
    if (codigo != null && codigo.isNotEmpty) {
      final porCodigo = await (_database.select(
        _database.productos,
      )..where((t) => t.codigoBarras.equals(codigo))).getSingleOrNull();
      if (porCodigo != null) return porCodigo.id;
    }
    final porNombre = await (_database.select(
      _database.productos,
    )..where((t) => t.nombre.equals(d.nombre))).getSingleOrNull();
    return porNombre?.id;
  }

  Future<String> _codigoUnico(ProductoDraft d) async {
    final codigo = d.codigoBarras?.trim();
    if (codigo != null && codigo.isNotEmpty) return codigo;
    var base = d.nombre
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (base.isEmpty) base = 'producto';
    var candidato = base;
    var sufijo = 2;
    while (await (_database.select(
          _database.productos,
        )..where((t) => t.codigoBarras.equals(candidato))).getSingleOrNull() !=
        null) {
      candidato = '${base}_$sufijo';
      sufijo++;
    }
    return candidato;
  }

  Future<List<List<String>>> _leerXlsxPrimeraHoja(String ruta) async {
    final bytes = await File(ruta).readAsBytes();
    final excel = xl.Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) return const [];
    final hoja = excel.tables.values.first;
    return [
      for (final fila in hoja.rows)
        [for (final celda in fila) (celda?.value?.toString() ?? '')],
    ];
  }

  // ===========================================================================
  // XLSX (escritura)
  // ===========================================================================

  /// Bytes de un .xlsx de una hoja con las filas dadas.
  static List<int> xlsxBytes(List<List<Object?>> filas, String hoja) {
    final excel = xl.Excel.createExcel();
    final nombreDefault = excel.getDefaultSheet() ?? 'Sheet1';
    final sheet = excel[nombreDefault];
    for (final fila in filas) {
      sheet.appendRow([
        for (final v in fila)
          switch (v) {
            null => null,
            bool b => xl.BoolCellValue(b),
            int n => xl.IntCellValue(n),
            double d => xl.DoubleCellValue(d),
            _ => xl.TextCellValue('$v'),
          },
      ]);
    }
    // OJO (verificado): rename DESPUÉS de escribir — renombrar antes
    // deja la referencia stale y el .xlsx sale con la hoja vacía.
    final destino = hoja.length > 31 ? hoja.substring(0, 31) : hoja;
    if (destino != nombreDefault) excel.rename(nombreDefault, destino);
    return excel.encode() ?? [];
  }

  // ===========================================================================
  // Exportación (datasets)
  // ===========================================================================

  Future<List<List<Object?>>> filasProductos() async {
    final rows = await _database.select(_database.productos).get();
    final cats = await _database.select(_database.categorias).get();
    final nombreCat = {for (final c in cats) c.id: c.nombre};
    return [
      [
        'codigo_barras',
        'nombre',
        'descripcion',
        'precio_costo',
        'precio_venta',
        'stock',
        'stock_minimo',
        'unidad_medida',
        'permite_decimales',
        'es_favorito',
        'categoria',
        'activo',
      ],
      for (final r in rows)
        [
          r.codigoBarras,
          r.nombre,
          r.descripcion ?? '',
          r.precioCosto,
          r.precioVenta,
          CurrencyUtils.cantidad(r.stockActual),
          CurrencyUtils.cantidad(r.stockMinimo),
          r.unidadMedida,
          r.permiteDecimales ? '1' : '0',
          r.esFavorito ? '1' : '0',
          r.categoriaId == null ? '' : (nombreCat[r.categoriaId] ?? ''),
          r.activo ? '1' : '0',
        ],
    ];
  }

  Future<List<List<Object?>>> filasVentas({
    required DateTime desde,
    required DateTime hasta,
  }) async {
    final rows =
        await (_database.select(_database.ventas)..where(
              (t) =>
                  t.fecha.isBiggerOrEqualValue(desde) &
                  t.fecha.isSmallerThanValue(
                    hasta.add(const Duration(days: 1)),
                  ),
            ))
            .get();
    rows.sort((a, b) => a.fecha.compareTo(b.fecha));
    final clientes = await _database.select(_database.clientes).get();
    final nombreCliente = {for (final c in clientes) c.id: c.nombre};
    final cajas = await _database.select(_database.cajas).get();
    final nombreCaja = {for (final c in cajas) c.id: c.nombre};
    String f(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return [
      [
        'folio',
        'fecha',
        'cliente',
        'caja',
        'tipo',
        'metodo_pago',
        'subtotal',
        'descuento',
        'total',
        'monto_pagado',
        'saldo_pendiente',
        'estado',
      ],
      for (final r in rows)
        [
          r.folio,
          f(r.fecha),
          r.clienteId == null ? '' : (nombreCliente[r.clienteId] ?? ''),
          nombreCaja[r.cajaId] ?? '${r.cajaId}',
          r.tipo,
          r.metodoPago,
          r.subtotal,
          r.descuento,
          r.total,
          r.montoPagado,
          r.saldoPendiente,
          r.estado,
        ],
    ];
  }

  Future<List<List<Object?>>> filasMovimientos() async {
    final rows = await _database.select(_database.movimientosStock).get();
    rows.sort((a, b) => a.fecha.compareTo(b.fecha));
    final productos = await _database.select(_database.productos).get();
    final nombreProd = {for (final pr in productos) pr.id: pr.nombre};
    return [
      [
        'fecha',
        'producto',
        'tipo',
        'cantidad',
        'stock_anterior',
        'stock_nuevo',
        'motivo',
      ],
      for (final r in rows)
        [
          r.fecha.toIso8601String(),
          nombreProd[r.productoId] ?? '${r.productoId}',
          r.tipo,
          CurrencyUtils.cantidad(r.cantidad),
          CurrencyUtils.cantidad(r.stockAnterior),
          CurrencyUtils.cantidad(r.stockNuevo),
          r.motivo,
        ],
    ];
  }

  Future<List<List<Object?>>> filasClientesFiados() async {
    final clientes = await _database.select(_database.clientes).get();
    final fiados = await _database.select(_database.fiadosCreditos).get();
    final porCliente = <int, List<db.FiadosCredito>>{};
    for (final f in fiados) {
      porCliente.putIfAbsent(f.clienteId, () => []).add(f);
    }
    return [
      [
        'cliente',
        'telefono',
        'direccion',
        'credito_disponible',
        'deuda_total',
        'fiado_monto',
        'fiado_pagado',
        'fiado_saldo',
        'fiado_estado',
      ],
      for (final c in clientes) ...[
        if ((porCliente[c.id] ?? const []).isEmpty)
          [
            c.nombre,
            c.telefono ?? '',
            c.direccion ?? '',
            c.creditoDisponible,
            c.deudaTotal,
            '',
            '',
            '',
            '',
          ]
        else
          for (final f in porCliente[c.id]!)
            [
              c.nombre,
              c.telefono ?? '',
              c.direccion ?? '',
              c.creditoDisponible,
              c.deudaTotal,
              f.monto,
              f.montoPagado,
              f.saldo,
              f.estado,
            ],
      ],
    ];
  }

  Future<List<List<Object?>>> filasGastos() async {
    final rows = await _database.select(_database.gastosCaja).get();
    rows.sort((a, b) => a.fecha.compareTo(b.fecha));
    final cajas = await _database.select(_database.cajas).get();
    final nombreCaja = {for (final c in cajas) c.id: c.nombre};
    final metodos = await _database.select(_database.metodosPago).get();
    final nombreMetodo = {for (final m in metodos) m.id: m.nombre};
    return [
      ['fecha', 'turno', 'concepto', 'categoria', 'metodo_pago', 'monto'],
      for (final r in rows)
        [
          r.fecha.toIso8601String(),
          nombreCaja[r.turnoCajaId] ?? '${r.turnoCajaId}',
          r.concepto,
          r.categoria,
          r.metodoPagoId == null ? '' : (nombreMetodo[r.metodoPagoId] ?? ''),
          r.monto,
        ],
    ];
  }

  Future<List<List<Object?>>> filasCortes() async {
    final rows = await _database.select(_database.corteCaja).get();
    rows.sort((a, b) => a.fecha.compareTo(b.fecha));
    final cajas = await _database.select(_database.cajas).get();
    final nombreCaja = {for (final c in cajas) c.id: c.nombre};
    return [
      [
        'fecha',
        'caja',
        'total_efectivo',
        'total_yape',
        'total_plin',
        'total_tarjeta',
        'total_transferencia',
        'total_fiado',
        'total_mixto',
        'saldo_esperado',
        'saldo_real',
        'diferencia',
        'estado',
      ],
      for (final r in rows)
        [
          r.fecha.toIso8601String(),
          nombreCaja[r.cajaId] ?? '${r.cajaId}',
          r.totalEfectivo,
          r.totalYape,
          r.totalPlin,
          r.totalTarjeta,
          r.totalTransferencia,
          r.totalFiado,
          r.totalMixto,
          r.saldoEsperado,
          r.saldoReal,
          r.diferencia,
          r.estado,
        ],
    ];
  }

  /// Escribe el dataset como .csv/.xlsx en caché y lo comparte con
  /// share_plus. Devuelve la ruta del archivo generado.
  Future<String> exportarYCompartir({
    required String nombreBase,
    required List<List<Object?>> filas,
    required bool esXlsx,
  }) async {
    final dir = Directory(
      p.join((await getTemporaryDirectory()).path, 'fluxo_export'),
    );
    await dir.create(recursive: true);
    final ext = esXlsx ? 'xlsx' : 'csv';
    final archivo = File(p.join(dir.path, '${nombreBase}_$ext'));
    if (esXlsx) {
      await archivo.writeAsBytes(xlsxBytes(filas, nombreBase));
    } else {
      await archivo.writeAsString(csvTexto(filas));
    }
    await Share.shareXFiles(
      [XFile(archivo.path)],
      text: 'Exportación FluxoGO — $nombreBase',
      subject: 'FluxoGO · $nombreBase',
    );
    return archivo.path;
  }
}
