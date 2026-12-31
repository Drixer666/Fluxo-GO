import 'package:supabase_flutter/supabase_flutter.dart';

/// Datasource de Supabase para el sync offline-first (Paso 28).
///
/// Responsabilidades:
/// * Espejo de columnas locales (Drift, nombres tal cual los genera el
///   codegen: 'codigoBarras', 'ItemsVenta'…) ↔ columnas remotas
///   (Postgres snake_case) mediante [specs].
/// * Mapeo fila-local → fila-remota (push) y fila-remota → valores
///   locales (pull), incluyendo la traducción de llaves foráneas
///   (int local ↔ uuid remoto) vía resolvers inyectados.
/// * Operaciones REST crudas: upsert por lote, tombstone y páginas de
///   pull incremental.
///
/// Tipos de columna en las specs:
/// * 'i' int · 'd' double/real · 's' string · 'b' bool · 't' DateTime
///   (local en segundos unix —formato nativo de Drift— → remoto ISO-8601)
/// * 'k' FK: int local → uuid remoto del padre ([padre] = tabla local)
/// * 'n' int local de trazabilidad SIN equivalente sync (usuarioId PIN
///   local): viaja como integer crudo, sin FK remota.
class SupabaseSyncDatasource {
  SupabaseSyncDatasource(this._client);

  final SupabaseClient _client;

  /// Tabla local (exacta, como la nombra Drift) → tabla remota.
  static const Map<String, String> tablaRemota = {
    'Configuracion': 'configuracion',
    'Categorias': 'categorias',
    'Productos': 'productos',
    'Clientes': 'clientes',
    'Cajas': 'cajas',
    'Ventas': 'ventas',
    'ItemsVenta': 'items_venta',
    'PagosVenta': 'pagos_venta',
    'FiadosCreditos': 'fiados_creditos',
    'MovimientosStock': 'movimientos_stock',
    'CorteCaja': 'cortes_caja',
  };

  /// Orden de push/pull respetando llaves foráneas (padres antes que
  /// hijos): configuración/negocio → catálogo → turnos/ventas →
  /// detalles → cortes.
  static const List<String> ordenPush = [
    'Configuracion',
    'Categorias',
    'Productos',
    'Clientes',
    'Cajas',
    'Ventas',
    'ItemsVenta',
    'PagosVenta',
    'FiadosCreditos',
    'MovimientosStock',
    'CorteCaja',
  ];

  /// PK local por tabla (Configuracion usa 'clave'; el resto 'id').
  static String pkLocal(String tabla) =>
      tabla == 'Configuracion' ? 'clave' : 'id';

  static const List<(String, String, String, String?)> _specConfiguracion = [
    ('valor', 'valor', 's', null),
  ];

  static const List<(String, String, String, String?)> _specCategorias = [
    ('nombre', 'nombre', 's', null),
    ('colorHex', 'color_hex', 's', null),
    ('activo', 'activo', 'b', null),
    ('createdAt', 'created_at', 't', null),
  ];

  static const List<(String, String, String, String?)> _specProductos = [
    ('codigoBarras', 'codigo_barras', 's', null),
    ('nombre', 'nombre', 's', null),
    ('descripcion', 'descripcion', 's', null),
    ('precioCosto', 'precio_costo', 'd', null),
    ('precioVenta', 'precio_venta', 'd', null),
    ('stockActual', 'stock_actual', 'i', null),
    ('stockMinimo', 'stock_minimo', 'i', null),
    ('categoriaId', 'categoria_id', 'k', 'Categorias'),
    ('unidad', 'unidad', 's', null),
    ('activo', 'activo', 'b', null),
    ('version', 'version', 'i', null),
    ('createdAt', 'created_at', 't', null),
  ];

  static const List<(String, String, String, String?)> _specClientes = [
    ('nombre', 'nombre', 's', null),
    ('telefono', 'telefono', 's', null),
    ('direccion', 'direccion', 's', null),
    ('creditoDisponible', 'credito_disponible', 'd', null),
    ('deudaTotal', 'deuda_total', 'd', null),
    ('activo', 'activo', 'b', null),
    ('createdAt', 'created_at', 't', null),
  ];

  static const List<(String, String, String, String?)> _specCajas = [
    ('nombre', 'nombre', 's', null),
    ('estado', 'estado', 's', null),
    ('saldoInicial', 'saldo_inicial', 'd', null),
    ('saldoActual', 'saldo_actual', 'd', null),
    ('usuarioId', 'usuario_id', 'n', null),
    ('fechaApertura', 'fecha_apertura', 't', null),
    ('fechaCierre', 'fecha_cierre', 't', null),
  ];

  static const List<(String, String, String, String?)> _specVentas = [
    ('folio', 'folio', 's', null),
    ('tipo', 'tipo', 's', null),
    ('clienteId', 'cliente_id', 'k', 'Clientes'),
    ('cajaId', 'caja_id', 'k', 'Cajas'),
    ('usuarioId', 'usuario_id', 'n', null),
    ('subtotal', 'subtotal', 'd', null),
    ('descuento', 'descuento', 'd', null),
    ('impuesto', 'impuesto', 'd', null),
    ('total', 'total', 'd', null),
    ('metodoPago', 'metodo_pago', 's', null),
    ('montoPagado', 'monto_pagado', 'd', null),
    ('saldoPendiente', 'saldo_pendiente', 'd', null),
    ('vuelto', 'vuelto', 'd', null),
    ('estado', 'estado', 's', null),
    ('fecha', 'fecha', 't', null),
    ('motivoAnulacion', 'motivo_anulacion', 's', null),
    ('fechaAnulacion', 'fecha_anulacion', 't', null),
    ('anuladaPorId', 'anulada_por_id', 'n', null),
  ];

  static const List<(String, String, String, String?)> _specItemsVenta = [
    ('ventaId', 'venta_id', 'k', 'Ventas'),
    ('productoId', 'producto_id', 'k', 'Productos'),
    ('codigoBarrasSnapshot', 'codigo_barras_snapshot', 's', null),
    ('nombreSnapshot', 'nombre_snapshot', 's', null),
    ('precioUnitario', 'precio_unitario', 'd', null),
    ('cantidad', 'cantidad', 'i', null),
    ('subtotal', 'subtotal', 'd', null),
    ('descuentoLinea', 'descuento_linea', 'd', null),
    ('stockNegativo', 'stock_negativo', 'b', null),
  ];

  static const List<(String, String, String, String?)> _specPagosVenta = [
    ('ventaId', 'venta_id', 'k', 'Ventas'),
    ('metodoCodigo', 'metodo_codigo', 's', null),
    ('monto', 'monto', 'd', null),
    ('montoRecibido', 'monto_recibido', 'd', null),
    ('vuelto', 'vuelto', 'd', null),
    ('referencia', 'referencia', 's', null),
    ('comprobanteRuta', 'comprobante_ruta', 's', null),
    ('estadoVerificacion', 'estado_verificacion', 's', null),
    ('fecha', 'fecha', 't', null),
  ];

  static const List<(String, String, String, String?)> _specFiados = [
    ('clienteId', 'cliente_id', 'k', 'Clientes'),
    ('ventaId', 'venta_id', 'k', 'Ventas'),
    ('monto', 'monto', 'd', null),
    ('montoPagado', 'monto_pagado', 'd', null),
    ('saldo', 'saldo', 'd', null),
    ('estado', 'estado', 's', null),
    ('fechaVencimiento', 'fecha_vencimiento', 't', null),
    ('notas', 'notas', 's', null),
  ];

  static const List<(String, String, String, String?)> _specMovimientos = [
    ('productoId', 'producto_id', 'k', 'Productos'),
    ('tipo', 'tipo', 's', null),
    ('cantidad', 'cantidad', 'i', null),
    ('stockAnterior', 'stock_anterior', 'i', null),
    ('stockNuevo', 'stock_nuevo', 'i', null),
    ('motivo', 'motivo', 's', null),
    ('referenciaId', 'referencia_id', 'n', null),
    ('usuarioId', 'usuario_id', 'n', null),
    ('fecha', 'fecha', 't', null),
  ];

  static const List<(String, String, String, String?)> _specCorteCaja = [
    ('cajaId', 'caja_id', 'k', 'Cajas'),
    ('fecha', 'fecha', 't', null),
    ('totalEfectivo', 'total_efectivo', 'd', null),
    ('totalYape', 'total_yape', 'd', null),
    ('totalPlin', 'total_plin', 'd', null),
    ('totalTarjeta', 'total_tarjeta', 'd', null),
    ('totalTransferencia', 'total_transferencia', 'd', null),
    ('totalFiado', 'total_fiado', 'd', null),
    ('totalMixto', 'total_mixto', 'd', null),
    ('saldoEsperado', 'saldo_esperado', 'd', null),
    ('saldoReal', 'saldo_real', 'd', null),
    ('diferencia', 'diferencia', 'd', null),
    ('estado', 'estado', 's', null),
    ('usuarioId', 'usuario_id', 'n', null),
  ];

  static final Map<String, List<(String, String, String, String?)>> specs = {
    'Configuracion': _specConfiguracion,
    'Categorias': _specCategorias,
    'Productos': _specProductos,
    'Clientes': _specClientes,
    'Cajas': _specCajas,
    'Ventas': _specVentas,
    'ItemsVenta': _specItemsVenta,
    'PagosVenta': _specPagosVenta,
    'FiadosCreditos': _specFiados,
    'MovimientosStock': _specMovimientos,
    'CorteCaja': _specCorteCaja,
  };

  /// Tablas padre cuyos mapas id↔uuid necesita el ciclo (en orden).
  static const List<String> padres = [
    'Categorias',
    'Clientes',
    'Cajas',
    'Productos',
    'Ventas',
  ];

  // =========================================================================
  // Operaciones REST
  // =========================================================================

  /// Upsert por lote (conflicto por id; Configuracion por user_id+clave).
  Future<void> upsertLote(String tabla, List<Map<String, Object?>> filas) {
    final onConflict =
        tabla == 'Configuracion' ? 'user_id,clave' : 'id';
    return _client.from(tablaRemota[tabla]!).upsert(filas,
        onConflict: onConflict);
  }

  /// Tombstone remoto (UPDATE de deleted_at; nunca DELETE físico — las
  /// tablas inmutables no tienen política DELETE en RLS).
  Future<void> tombstone(String tabla, String remoteId) {
    return _client
        .from(tablaRemota[tabla]!)
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', remoteId);
  }

  /// Página de pull incremental: filas con updated_at > [desde],
  /// ordenadas por updated_at, rango [desdeFila, hastaFila].
  Future<List<Map<String, Object?>>> pagina(
    String tabla,
    DateTime desde,
    int desdeFila,
    int hastaFila,
  ) async {
    final data = await _client
        .from(tablaRemota[tabla]!)
        .select()
        .gt('updated_at', desde.toUtc().toIso8601String())
        .order('updated_at')
        .range(desdeFila, hastaFila);
    return data.cast<Map<String, Object?>>();
  }

  // =========================================================================
  // Mapeos
  // =========================================================================

  /// Fila local (mapa de [QueryRow.data]: claves = columnas locales,
  /// valores crudos de SQLite —DateTime en segundos unix—) → fila
  /// remota. Devuelve `null` si una FK apunta a un padre cuyo uuid
  /// remoto aún no existe (la fila se conserva en cola para el
  /// siguiente ciclo).
  Map<String, Object?>? filaARemota(
    String tabla,
    Map<String, Object?> fila,
    String userId,
    String? Function(String padre, Object idLocal) fkRemota,
  ) {
    final out = <String, Object?>{'user_id': userId};
    for (final (loc, rem, tipo, padre) in specs[tabla]!) {
      final v = fila[loc];
      switch (tipo) {
        case 'k':
          if (v == null) {
            out[rem] = null;
          } else {
            final uuid = fkRemota(padre!, v);
            if (uuid == null) return null; // padre no sincronizado aún
            out[rem] = uuid;
          }
        case 't':
          out[rem] = _aIso(v);
        case 'b':
          // Local: bool crudo de SQLite (0/1, mapeo nativo de Drift);
          // remoto: JSON boolean.
          out[rem] = v == null ? null : (v is bool ? v : (v as num) != 0);
        default:
          out[rem] = v; // i, d, s, n
      }
    }
    return out;
  }

  /// Fila remota (JSON PostgREST) → valores locales con tipos Dart
  /// (DateTime parseados, FK uuid→int local). `null` si una FK obligatoria
  /// no resuelve (la fila se omite en este ciclo; el padre llegará antes
  /// por el orden de llaves).
  Map<String, Object?>? filaALocal(
    String tabla,
    Map<String, Object?> fila,
    int? Function(String padre, String uuidRemoto) fkLocal,
  ) {
    final out = <String, Object?>{};
    for (final (loc, rem, tipo, padre) in specs[tabla]!) {
      final v = fila[rem];
      switch (tipo) {
        case 'k':
          if (v == null) {
            out[loc] = null;
          } else {
            final id = fkLocal(padre!, v as String);
            if (id == null) return null;
            out[loc] = id;
          }
        case 't':
          out[loc] = v == null ? null : DateTime.parse(v as String);
        default:
          out[loc] = v; // i, d, s, b, n
      }
    }
    return out;
  }

  /// Segundos unix (formato nativo de Drift para DateTime) o DateTime
  /// → ISO-8601 UTC para Postgres.
  static String? _aIso(Object? v) {
    if (v == null) return null;
    if (v is DateTime) return v.toUtc().toIso8601String();
    if (v is int) {
      return DateTime.fromMillisecondsSinceEpoch(v * 1000)
          .toUtc()
          .toIso8601String();
    }
    if (v is String) return DateTime.parse(v).toUtc().toIso8601String();
    return null;
  }
}
