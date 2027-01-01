import 'package:supabase_flutter/supabase_flutter.dart';

/// Datasource de Supabase para el sync offline-first (Paso 28).
///
/// Responsabilidades:
/// * Espejo de columnas locales ↔ remotas mediante [specs]. **Los nombres
///   locales son los SQL reales de Drift** (snake_case: 'codigo_barras',
///   'remote_id'…) — verificado en el .g.dart generado; los getters Dart
///   ('codigoBarras') NO son los nombres SQL. Las columnas remotas
///   (Postgres, snake_case a propósito) coinciden 1:1 con las locales.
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

  /// Tabla local (snake_case real de Drift) → tabla remota (Postgres).
  static const Map<String, String> tablaRemota = {
    'configuracion': 'configuracion',
    'categorias': 'categorias',
    'productos': 'productos',
    'clientes': 'clientes',
    'metodos_pago': 'metodos_pago',
    'cajas': 'cajas',
    'gastos_caja': 'gastos_caja',
    'carritos_pausados': 'carritos_pausados',
    'proveedores': 'proveedores',
    'ventas': 'ventas',
    'items_venta': 'items_venta',
    'pagos_venta': 'pagos_venta',
    'fiados_creditos': 'fiados_creditos',
    'movimientos_stock': 'movimientos_stock',
    'corte_caja': 'cortes_caja',
  };

  /// Orden de push/pull respetando llaves foráneas (padres antes que
  /// hijos): configuración/negocio → catálogo → turnos/ventas →
  /// detalles → cortes.
  static const List<String> ordenPush = [
    'configuracion',
    'categorias',
    'proveedores',
    'productos',
    'clientes',
    'metodos_pago',
    'cajas',
    'gastos_caja',
    'ventas',
    'carritos_pausados',
    'items_venta',
    'pagos_venta',
    'fiados_creditos',
    'movimientos_stock',
    'corte_caja',
  ];

  /// Tablas padre cuyos mapas id↔uuid necesita el ciclo (en orden).
  static const List<String> padres = [
    'categorias',
    'proveedores',
    'clientes',
    'metodos_pago',
    'cajas',
    'productos',
    'ventas',
  ];

  /// PK local por tabla (configuracion usa 'clave'; el resto 'id').
  static String pkLocal(String tabla) =>
      tabla == 'configuracion' ? 'clave' : 'id';

  // Especificaciones de columnas: (columna SQL local, columna remota,
  // tipo, tabla padre si es FK). Nombres locales = SQL reales de Drift.
  static const List<(String, String, String, String?)> _specConfiguracion = [
    ('valor', 'valor', 's', null),
  ];

  static const List<(String, String, String, String?)> _specCategorias = [
    ('nombre', 'nombre', 's', null),
    ('color_hex', 'color_hex', 's', null),
    ('activo', 'activo', 'b', null),
    ('orden', 'orden', 'i', null),
    ('created_at', 'created_at', 't', null),
  ];

  static const List<(String, String, String, String?)> _specProductos = [
    ('codigo_barras', 'codigo_barras', 's', null),
    ('nombre', 'nombre', 's', null),
    ('descripcion', 'descripcion', 's', null),
    ('precio_costo', 'precio_costo', 'd', null),
    ('precio_venta', 'precio_venta', 'd', null),
    ('stock_actual', 'stock_actual', 'd', null),
    ('stock_minimo', 'stock_minimo', 'd', null),
    ('categoria_id', 'categoria_id', 'k', 'categorias'),
    ('unidad_medida', 'unidad_medida', 's', null),
    ('permite_decimales', 'permite_decimales', 'b', null),
    ('es_favorito', 'es_favorito', 'b', null),
    ('proveedor_id', 'proveedor_id', 'k', 'proveedores'),
    ('controla_vencimiento', 'controla_vencimiento', 'b', null),
    ('fecha_vencimiento', 'fecha_vencimiento', 't', null),
    ('activo', 'activo', 'b', null),
    ('version', 'version', 'i', null),
    ('created_at', 'created_at', 't', null),
  ];

  static const List<(String, String, String, String?)> _specClientes = [
    ('nombre', 'nombre', 's', null),
    ('telefono', 'telefono', 's', null),
    ('direccion', 'direccion', 's', null),
    ('credito_disponible', 'credito_disponible', 'd', null),
    ('deuda_total', 'deuda_total', 'd', null),
    ('activo', 'activo', 'b', null),
    ('created_at', 'created_at', 't', null),
  ];

  static const List<(String, String, String, String?)> _specCajas = [
    ('nombre', 'nombre', 's', null),
    ('estado', 'estado', 's', null),
    ('saldo_inicial', 'saldo_inicial', 'd', null),
    ('saldo_actual', 'saldo_actual', 'd', null),
    ('usuario_id', 'usuario_id', 'n', null),
    ('fecha_apertura', 'fecha_apertura', 't', null),
    ('fecha_cierre', 'fecha_cierre', 't', null),
  ];

  static const List<(String, String, String, String?)> _specVentas = [
    ('folio', 'folio', 's', null),
    ('tipo', 'tipo', 's', null),
    ('cliente_id', 'cliente_id', 'k', 'clientes'),
    ('caja_id', 'caja_id', 'k', 'cajas'),
    ('usuario_id', 'usuario_id', 'n', null),
    ('subtotal', 'subtotal', 'd', null),
    ('descuento', 'descuento', 'd', null),
    ('impuesto', 'impuesto', 'd', null),
    ('total', 'total', 'd', null),
    ('metodo_pago', 'metodo_pago', 's', null),
    ('monto_pagado', 'monto_pagado', 'd', null),
    ('saldo_pendiente', 'saldo_pendiente', 'd', null),
    ('vuelto', 'vuelto', 'd', null),
    ('estado', 'estado', 's', null),
    ('fecha', 'fecha', 't', null),
    ('motivo_anulacion', 'motivo_anulacion', 's', null),
    ('fecha_anulacion', 'fecha_anulacion', 't', null),
    ('anulada_por_id', 'anulada_por_id', 'n', null),
  ];

  static const List<(String, String, String, String?)> _specItemsVenta = [
    ('venta_id', 'venta_id', 'k', 'ventas'),
    ('producto_id', 'producto_id', 'k', 'productos'),
    ('codigo_barras_snapshot', 'codigo_barras_snapshot', 's', null),
    ('nombre_snapshot', 'nombre_snapshot', 's', null),
    ('precio_unitario', 'precio_unitario', 'd', null),
    ('cantidad', 'cantidad', 'd', null),
    ('subtotal', 'subtotal', 'd', null),
    ('descuento_linea', 'descuento_linea', 'd', null),
    ('stock_negativo', 'stock_negativo', 'b', null),
    ('costo_unitario', 'costo_unitario', 'd', null),
  ];

  static const List<(String, String, String, String?)> _specMetodosPago = [
    ('codigo', 'codigo', 's', null),
    ('nombre', 'nombre', 's', null),
    ('grupo', 'grupo', 's', null),
    ('requiere_referencia', 'requiere_referencia', 'b', null),
    ('afecta_caja_fisica', 'afecta_caja_fisica', 'b', null),
    ('activo', 'activo', 'b', null),
    ('orden', 'orden', 'i', null),
    ('es_predeterminado', 'es_predeterminado', 'b', null),
  ];

  static const List<(String, String, String, String?)> _specGastosCaja = [
    ('turno_caja_id', 'turno_caja_id', 'k', 'cajas'),
    ('monto', 'monto', 'd', null),
    ('concepto', 'concepto', 's', null),
    ('categoria', 'categoria', 's', null),
    ('metodo_pago_id', 'metodo_pago_id', 'k', 'metodos_pago'),
    ('fecha', 'fecha', 't', null),
  ];

  static const List<(String, String, String, String?)> _specProveedores = [
    ('nombre', 'nombre', 's', null),
    ('telefono', 'telefono', 's', null),
    ('nota', 'nota', 's', null),
  ];

  static const List<(String, String, String, String?)> _specCarritos = [
    ('etiqueta', 'etiqueta', 's', null),
    ('fecha', 'fecha', 't', null),
    ('items_json', 'items_json', 's', null),
  ];

  static const List<(String, String, String, String?)> _specPagosVenta = [
    ('venta_id', 'venta_id', 'k', 'ventas'),
    ('metodo_codigo', 'metodo_codigo', 's', null),
    ('metodo_pago_id', 'metodo_pago_id', 'k', 'metodos_pago'),
    ('monto', 'monto', 'd', null),
    ('monto_recibido', 'monto_recibido', 'd', null),
    ('vuelto', 'vuelto', 'd', null),
    ('referencia', 'referencia', 's', null),
    ('comprobante_ruta', 'comprobante_ruta', 's', null),
    ('estado_verificacion', 'estado_verificacion', 's', null),
    ('fecha', 'fecha', 't', null),
  ];

  static const List<(String, String, String, String?)> _specFiados = [
    ('cliente_id', 'cliente_id', 'k', 'clientes'),
    ('venta_id', 'venta_id', 'k', 'ventas'),
    ('monto', 'monto', 'd', null),
    ('monto_pagado', 'monto_pagado', 'd', null),
    ('saldo', 'saldo', 'd', null),
    ('estado', 'estado', 's', null),
    ('fecha_vencimiento', 'fecha_vencimiento', 't', null),
    ('notas', 'notas', 's', null),
  ];

  static const List<(String, String, String, String?)> _specMovimientos = [
    ('producto_id', 'producto_id', 'k', 'productos'),
    ('tipo', 'tipo', 's', null),
    ('cantidad', 'cantidad', 'd', null),
    ('stock_anterior', 'stock_anterior', 'd', null),
    ('stock_nuevo', 'stock_nuevo', 'd', null),
    ('motivo', 'motivo', 's', null),
    ('referencia_id', 'referencia_id', 'n', null),
    ('usuario_id', 'usuario_id', 'n', null),
    ('fecha', 'fecha', 't', null),
  ];

  static const List<(String, String, String, String?)> _specCorteCaja = [
    ('caja_id', 'caja_id', 'k', 'cajas'),
    ('fecha', 'fecha', 't', null),
    ('total_efectivo', 'total_efectivo', 'd', null),
    ('total_yape', 'total_yape', 'd', null),
    ('total_plin', 'total_plin', 'd', null),
    ('total_tarjeta', 'total_tarjeta', 'd', null),
    ('total_transferencia', 'total_transferencia', 'd', null),
    ('total_fiado', 'total_fiado', 'd', null),
    ('total_mixto', 'total_mixto', 'd', null),
    ('saldo_esperado', 'saldo_esperado', 'd', null),
    ('saldo_real', 'saldo_real', 'd', null),
    ('diferencia', 'diferencia', 'd', null),
    ('estado', 'estado', 's', null),
    ('usuario_id', 'usuario_id', 'n', null),
  ];

  static final Map<String, List<(String, String, String, String?)>> specs = {
    'configuracion': _specConfiguracion,
    'categorias': _specCategorias,
    'productos': _specProductos,
    'clientes': _specClientes,
    'cajas': _specCajas,
    'ventas': _specVentas,
    'items_venta': _specItemsVenta,
    'metodos_pago': _specMetodosPago,
    'gastos_caja': _specGastosCaja,
    'pagos_venta': _specPagosVenta,
    'fiados_creditos': _specFiados,
    'movimientos_stock': _specMovimientos,
    'corte_caja': _specCorteCaja,
    'carritos_pausados': _specCarritos,
    'proveedores': _specProveedores,
  };

  // =========================================================================
  // Operaciones REST
  // =========================================================================

  /// Upsert por lote (conflicto por id; configuracion por user_id+clave).
  Future<void> upsertLote(String tabla, List<Map<String, Object?>> filas) {
    final onConflict = tabla == 'configuracion' ? 'user_id,clave' : 'id';
    return _client
        .from(tablaRemota[tabla]!)
        .upsert(filas, onConflict: onConflict);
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

  /// Fila local (mapa de [QueryRow.data]: claves = columnas SQL locales,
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
