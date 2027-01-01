import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'app_database.g.dart';

// =============================================================================
// TABLAS
// =============================================================================

class Categorias extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nombre => text().withLength(min: 1, max: 100)();
  TextColumn? get colorHex => text().nullable()();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();
  // === Fase 3: orden en chips del POS ===
  IntColumn get orden => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now())();

  // === Sync (esquema v3): uuid remoto + marca temporal + tombstone ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

/// Proveedores (Fase 4.2): origen de reposición por producto.
class Proveedores extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nombre => text().withLength(min: 1, max: 200)();
  TextColumn? get telefono => text().nullable()();
  TextColumn? get nota => text().nullable()();

  // === Sync (esquema v6) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

class Productos extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get codigoBarras => text().unique()();
  TextColumn get nombre => text().withLength(min: 1, max: 200)();
  TextColumn? get descripcion => text().nullable()();
  RealColumn get precioCosto => real().withDefault(const Constant(0))();
  RealColumn get precioVenta => real().withDefault(const Constant(0))();
  // === Fase 3 (v5): stock decimal (venta fraccionada) ===
  RealColumn get stockActual => real().withDefault(const Constant(0))();
  RealColumn get stockMinimo => real().withDefault(const Constant(0))();
  IntColumn? get categoriaId =>
      integer().nullable().references(Categorias, #id)();
  TextColumn get unidadMedida => text().withDefault(const Constant('und'))();
  BoolColumn get permiteDecimales =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get esFavorito => boolean().withDefault(const Constant(false))();
  // === Fase 4: proveedor y vencimiento ===
  IntColumn? get proveedorId =>
      integer().nullable().references(Proveedores, #id)();
  BoolColumn get controlaVencimiento =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn? get fechaVencimiento => dateTime().nullable()();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now())();

  // === Sync (esquema v3): updatedAt ya existía arriba ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

class Configuracion extends Table {
  TextColumn get clave => text()();
  TextColumn get valor => text()();

  // === Sync (esquema v3) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {clave};
}

class Usuarios extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get username => text().unique()();
  TextColumn get rol => text().withDefault(const Constant('cajero'))();
  TextColumn get pinHash => text()();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now())();
}

class Cajas extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nombre => text()();
  TextColumn get estado => text().withDefault(const Constant('abierta'))();
  RealColumn get saldoInicial => real().withDefault(const Constant(0))();
  RealColumn get saldoActual => real().withDefault(const Constant(0))();
  IntColumn get usuarioId => integer().references(Usuarios, #id)();
  DateTimeColumn? get fechaApertura => dateTime().nullable()();
  DateTimeColumn? get fechaCierre => dateTime().nullable()();

  // === Sync (esquema v3) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

class Clientes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nombre => text().withLength(min: 1, max: 200)();
  TextColumn? get telefono =>
      text().nullable()(); // NULL permitido, sin UNIQUE estricto
  TextColumn? get direccion => text().nullable()();
  RealColumn get creditoDisponible => real().withDefault(const Constant(0))();
  RealColumn get deudaTotal => real().withDefault(const Constant(0))();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now())();

  // === Sync (esquema v3) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

class MetodosPago extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get codigo => text()
      .unique()(); // efectivo, yape, plin, tarjeta, transferencia, fiado, mixto
  TextColumn get nombre => text()();
  BoolColumn get requiereReferencia =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get afectaCajaFisica =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();

  // === Configurables + Sync (esquema v4, Fase 2) ===
  // grupo: efectivo | digital | tarjeta | transferencia | otro
  TextColumn get grupo => text().withDefault(const Constant('otro'))();
  IntColumn get orden => integer().withDefault(const Constant(0))();
  BoolColumn get esPredeterminado =>
      boolean().withDefault(const Constant(false))();
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

class Ventas extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get folio => text().unique()();
  TextColumn get tipo => text()(); // venta | fiado
  IntColumn? get clienteId => integer().nullable().references(Clientes, #id)();
  IntColumn get cajaId => integer().references(Cajas, #id)();
  IntColumn get usuarioId => integer().references(Usuarios, #id)();
  RealColumn get subtotal => real().withDefault(const Constant(0))();
  RealColumn get descuento => real().withDefault(const Constant(0))();
  RealColumn get impuesto => real().withDefault(const Constant(0))();
  RealColumn get total => real().withDefault(const Constant(0))();
  TextColumn get metodoPago => text()(); // efectivo | yape | plin | tarjeta | transferencia | fiado | mixto

  // === AJUSTE OBLIGATORIO ===
  RealColumn get montoPagado => real().withDefault(const Constant(0))();
  RealColumn get saldoPendiente => real().withDefault(const Constant(0))();
  RealColumn get vuelto => real().withDefault(const Constant(0))();

  TextColumn get estado => text().withDefault(const Constant('completada'))();
  BoolColumn get sincronizado => boolean().withDefault(const Constant(false))();
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();

  // === Traza de anulación (esquema v2): nunca se borra una venta,
  // se marca y se registra quién, cuándo y por qué. ===
  TextColumn? get motivoAnulacion => text().nullable()();
  DateTimeColumn? get fechaAnulacion => dateTime().nullable()();
  IntColumn? get anuladaPorId =>
      integer().nullable().references(Usuarios, #id)();

  // === Sync (esquema v3) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

class ItemsVenta extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get ventaId => integer().references(Ventas, #id)();
  IntColumn get productoId => integer().references(Productos, #id)();
  TextColumn get codigoBarrasSnapshot => text()();
  TextColumn get nombreSnapshot => text()();
  RealColumn get precioUnitario => real().withDefault(const Constant(0))();
  RealColumn get cantidad =>
      real().withDefault(const Constant(1))(); // Fase 3: decimal
  RealColumn get subtotal => real().withDefault(const Constant(0))();
  RealColumn get descuentoLinea => real().withDefault(const Constant(0))();
  BoolColumn get stockNegativo => boolean().withDefault(
    const Constant(false),
  )(); // alerta visual, no bloquea

  // === Fase 4.1: costo capturado al vender (histórico inmutable) ===
  RealColumn get costoUnitario => real().withDefault(const Constant(0))();

  // === Sync (esquema v3) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

class PagosVenta extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get ventaId => integer().references(Ventas, #id)();
  TextColumn get metodoCodigo => text()(); // referencia a MetodosPago.codigo
  // === Fase 2: vínculo al medio configurable (nullable: pagos históricos
  // y métodos POS especiales como 'fiado'/'mixto' no tienen fila) ===
  IntColumn? get metodoPagoId =>
      integer().nullable().references(MetodosPago, #id)();
  RealColumn get monto => real().withDefault(const Constant(0))();
  RealColumn get montoRecibido => real().withDefault(const Constant(0))();
  RealColumn get vuelto => real().withDefault(const Constant(0))();
  TextColumn? get referencia => text().nullable()();
  TextColumn? get comprobanteRuta => text().nullable()();
  TextColumn get estadoVerificacion => text().withDefault(
    const Constant('pendiente'),
  )(); // pendiente | verificado | rechazado
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();

  // === Sync (esquema v3) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

class FiadosCreditos extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get clienteId => integer().references(Clientes, #id)();
  IntColumn? get ventaId => integer().nullable().references(Ventas, #id)();
  RealColumn get monto => real().withDefault(const Constant(0))();
  RealColumn get montoPagado => real().withDefault(const Constant(0))();
  RealColumn get saldo => real().withDefault(const Constant(0))();
  TextColumn get estado => text().withDefault(
    const Constant('pendiente'),
  )(); // pendiente | parcial | pagado | anulado
  DateTimeColumn? get fechaVencimiento => dateTime().nullable()();
  TextColumn? get notas => text().nullable()();

  // === Sync (esquema v3) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

class MovimientosStock extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productoId => integer().references(Productos, #id)();
  TextColumn get tipo =>
      text()(); // entrada | salida | ajuste | venta | devolucion
  RealColumn get cantidad => real()(); // Fase 3: decimal
  RealColumn get stockAnterior => real()();
  RealColumn get stockNuevo => real()();
  TextColumn get motivo => text()();
  IntColumn? get referenciaId => integer().nullable()();
  IntColumn get usuarioId => integer().references(Usuarios, #id)();
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();

  // === Sync (esquema v3) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

class CorteCaja extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get cajaId => integer().references(Cajas, #id)();
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();

  // === DESGLOSE POR MÉTODO ===
  RealColumn get totalEfectivo => real().withDefault(const Constant(0))();
  RealColumn get totalYape => real().withDefault(const Constant(0))();
  RealColumn get totalPlin => real().withDefault(const Constant(0))();
  RealColumn get totalTarjeta => real().withDefault(const Constant(0))();
  RealColumn get totalTransferencia => real().withDefault(const Constant(0))();
  RealColumn get totalFiado => real().withDefault(const Constant(0))();
  RealColumn get totalMixto => real().withDefault(const Constant(0))();

  // === CUADRE EFECTIVO FÍSICO ===
  RealColumn get saldoEsperado => real().withDefault(const Constant(0))();
  RealColumn get saldoReal => real().withDefault(const Constant(0))();
  RealColumn get diferencia => real().withDefault(const Constant(0))();

  TextColumn get estado => text().withDefault(
    const Constant('pendiente'),
  )(); // pendiente | cuadrado | desajustado
  IntColumn get usuarioId => integer().references(Usuarios, #id)();

  // === Sync (esquema v3) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

/// Egresos de caja (Fase 2): salidas de dinero del turno (proveedor,
/// pasaje, servicios, retiro del dueño u otro). Al cerrar la caja, el
/// efectivo esperado resta los egresos pagados en efectivo.
class GastosCaja extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get turnoCajaId => integer().references(Cajas, #id)();
  RealColumn get monto => real().withDefault(const Constant(0))();
  TextColumn get concepto => text()();
  // proveedor | pasaje | servicio | retiro_dueno | otro
  TextColumn get categoria => text().withDefault(const Constant('otro'))();
  IntColumn? get metodoPagoId =>
      integer().nullable().references(MetodosPago, #id)();
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();

  // === Sync (esquema v4) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();
}

/// Carritos pausados (Fase 3.3): ventas en espera persistidas con nota
/// opcional. PK texto (uuid generado en la app); items serializados en
/// JSON. Sincronizable (PK texto + remote_id).
class CarritosPausados extends Table {
  TextColumn get id => text()();
  TextColumn? get etiqueta => text().nullable()();
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();
  TextColumn get itemsJson => text()();

  // === Sync (esquema v5) ===
  TextColumn? get remoteId => text().nullable()();
  DateTimeColumn? get updatedAt =>
      dateTime().nullable().clientDefault(() => DateTime.now())();
  DateTimeColumn? get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Backups extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nombreArchivo => text()();
  TextColumn get ruta => text()();
  TextColumn get tipo => text()(); // exportar | importar
  IntColumn get tamano => integer()();
  TextColumn get checksum => text()();
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();
}

// =============================================================================
// SYNC (esquema v3) — cola de cambios + meta de aplicación de pull
// =============================================================================

/// Cola de cambios locales pendientes de subir (Paso 28).
///
/// La llenan los triggers SQLite `_syncSchemaSqlPara()` dentro de la MISMA
/// transacción de cada escritura local (requisito del diseño offline-first):
/// todo INSERT/UPDATE/DELETE sobre las 11 tablas sincronizables encola su
/// operación. `createdAt` son milisegundos unix escritos por el trigger
/// (entero crudo, sin depender del mapeo de fechas de Drift).
/// Historial local del Asistente IA (Fase 5).
///
/// INTENCIONALMENTE NO SINCRIZADA: no tiene `remote_id`/`updated_at`/
/// `deleted_at` ni triggers (mismo patrón que [Backups]). Son
/// conversaciones desechables por dispositivo; el push/pull del motor de
/// sync nunca la ve porque no está en las specs de datasource.
class AiMessages extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// 'user' | 'assistant'.
  TextColumn get role => text().withLength(min: 1, max: 16)();

  /// Texto del mensaje (usuario o respuesta final del asistente).
  TextColumn get content => text()();

  /// Modelo NVIDIA NIM que generó la respuesta (solo en role='assistant').
  TextColumn? get modelo => text().nullable()();

  /// JSON con las fuentes usadas en la respuesta: nombres de herramientas
  /// consultadas o 'snapshot'. Habilita el "Ver fuente de datos" de la UI.
  TextColumn? get fuentes => text().nullable()();

  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now())();
}

class SyncQueue extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Nombre EXACTO de la tabla local (p.ej. 'ItemsVenta').
  TextColumn get tabla => text()();

  /// PK local del registro como texto (id entero o clave de configuración).
  TextColumn get recordId => text()();

  /// 'insert' | 'update' | 'delete'.
  TextColumn get operation => text()();

  /// uuid remoto capturado por el trigger EN EL MOMENTO de la operación
  /// (OLD.remoteId en DELETE: la fila ya no existirá para leerlo después;
  /// es lo que permite construir el tombstone remoto).
  TextColumn? get remoteId => text().nullable()();

  /// Milisegundos unix (escritos por el trigger).
  IntColumn get createdAt => integer()();

  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
}

/// Metadatos clave/valor del sync. Usada por el trigger con la bandera
/// 'applying' (el pull aplica filas SIN re-encolar cambios) y cualquier
/// marca futura. SIN triggers propios.
class SyncMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

// =============================================================================
// BASE DE DATOS
// =============================================================================

@DriftDatabase(
  tables: [
    Categorias,
    Proveedores,
    Productos,
    Configuracion,
    Usuarios,
    Cajas,
    Clientes,
    MetodosPago,
    Ventas,
    ItemsVenta,
    PagosVenta,
    FiadosCreditos,
    MovimientosStock,
    CorteCaja,
    GastosCaja,
    CarritosPausados,
    Backups,
    AiMessages,
    SyncQueue,
    SyncMeta,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// Constructor para tests con un executor en memoria, p. ej.
  /// `AppDatabase.forTesting(NativeDatabase.memory())`.
  AppDatabase.forTesting(QueryExecutor executor) : super(executor);

  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _instalarEsquemaSync();
    },
    // Red de seguridad (fix 01-ene-2027): en CADA apertura —aunque no
    // haya migración pendiente— se reinstalan los índices/triggers de
    // sync de las tablas existentes (todo IF NOT EXISTS). Repara
    // estados parciales de versiones antiguas y trigger/índices que
    // `alterTable` pueda dejar fuera.
    beforeOpen: (_) => _instalarEsquemaSync(),
    onUpgrade: (Migrator m, int oldVersion, int newVersion) async {
      // TODAS las migraciones son idempotentes (fix 01-ene-2027): cada
      // addColumn/createTable/rename verifica antes con PRAGMA table_info
      // / sqlite_master si el objeto ya existe. Una instalación con el
      // esquema adelantado (builds de desarrollo que crearon columnas
      // nuevas con user_version viejo) reintentada por un APK oficial
      // abre sin "duplicate column name" y sin perder datos.
      //
      // v1 -> v2: traza de anulación en ventas (columnas nullable,
      // no destructivo: las ventas existentes quedan con null).
      if (oldVersion < 2) {
        await _addColumna(
          'ventas',
          'motivo_anulacion',
          () => m.addColumn(ventas, ventas.motivoAnulacion),
        );
        await _addColumna(
          'ventas',
          'fecha_anulacion',
          () => m.addColumn(ventas, ventas.fechaAnulacion),
        );
        await _addColumna(
          'ventas',
          'anulada_por_id',
          () => m.addColumn(ventas, ventas.anuladaPorId),
        );
      }
      // v2 -> v3: sincronización en la nube (Paso 28). No destructivo:
      // las columnas nuevas son nullable (las filas existentes quedan con
      // NULL en updatedAt/deletedAt hasta su primer cambio local, que el
      // trigger marca y sellar). Las tablas sync nacen vacías.
      if (oldVersion < 3) {
        await _crearTabla('sync_queue', () => m.createTable(syncQueue));
        await _crearTabla('sync_meta', () => m.createTable(syncMeta));
        for (final (tabla, cols) in [
          ('categorias', ['remote_id', 'updated_at', 'deleted_at']),
          ('productos', ['remote_id', 'deleted_at']),
          ('configuracion', ['remote_id', 'updated_at', 'deleted_at']),
          ('cajas', ['remote_id', 'updated_at', 'deleted_at']),
          ('clientes', ['remote_id', 'updated_at', 'deleted_at']),
          ('ventas', ['remote_id', 'updated_at', 'deleted_at']),
          ('items_venta', ['remote_id', 'updated_at', 'deleted_at']),
          ('pagos_venta', ['remote_id', 'updated_at', 'deleted_at']),
          ('fiados_creditos', ['remote_id', 'updated_at', 'deleted_at']),
          ('movimientos_stock', ['remote_id', 'updated_at', 'deleted_at']),
          ('corte_caja', ['remote_id', 'updated_at', 'deleted_at']),
        ]) {
          for (final col in cols) {
            await _addColumnaSimple(tabla, col);
          }
        }
        await _instalarEsquemaSync();
      }
      // v3 -> v4 (Fase 2): medios de pago configurables sincronizables,
      // vínculo pago→medio y tabla de egresos de caja. No destructivo:
      // columnas nuevas con default; gastos_caja nace vacía.
      if (oldVersion < 4) {
        await _addColumna(
          'metodos_pago',
          'grupo',
          () => m.addColumn(metodosPago, metodosPago.grupo),
        );
        await _addColumna(
          'metodos_pago',
          'orden',
          () => m.addColumn(metodosPago, metodosPago.orden),
        );
        await _addColumna(
          'metodos_pago',
          'es_predeterminado',
          () => m.addColumn(metodosPago, metodosPago.esPredeterminado),
        );
        await _addColumna(
          'metodos_pago',
          'remote_id',
          () => m.addColumn(metodosPago, metodosPago.remoteId),
        );
        await _addColumna(
          'metodos_pago',
          'updated_at',
          () => m.addColumn(metodosPago, metodosPago.updatedAt),
        );
        await _addColumna(
          'metodos_pago',
          'deleted_at',
          () => m.addColumn(metodosPago, metodosPago.deletedAt),
        );
        await _addColumna(
          'pagos_venta',
          'metodo_pago_id',
          () => m.addColumn(pagosVenta, pagosVenta.metodoPagoId),
        );
        await _crearTabla('gastos_caja', () => m.createTable(gastosCaja));
        await _instalarEsquemaSync();
      }
      // v4 -> v5 (Fase 3): decimales + unidad_medida + favoritos +
      // carritos pausados. No destructivo: rename de columna (sin tocar
      // datos), alterTable recrea con los nuevos tipos conservando las
      // filas, y las columnas nuevas nacen con su DEFAULT.
      if (oldVersion < 5) {
        // Rename solo si falta unidad_medida y todavía existe 'unidad'
        // (esquema adelantado: ya renombrado → no-op).
        final faltaRenombrar =
            await _columnaExiste('productos', 'unidad') &&
            !await _columnaExiste('productos', 'unidad_medida');
        if (faltaRenombrar) {
          await m.database.customStatement(
            'ALTER TABLE productos RENAME COLUMN unidad TO unidad_medida',
          );
        }
        // FIX 01-ene-2027 (`no such column: "permite_decimales"`): el
        // INSERT..SELECT de drift asume que la tabla origen tiene TODAS
        // las columnas de la clase ACTUAL (salvo las declaradas en
        // newColumns, que no usamos). Una tabla de una versión anterior
        // o de un build de desarrollo no las tiene y la reconstrucción
        // entera fallaba. Se completan antes con PRAGMA + defaults.
        await _asegurarColumnasParaAlterTable(
          'productos',
          _columnasPostV1Productos,
        );
        await _asegurarColumnasParaAlterTable(
          'items_venta',
          _columnasPostV1ItemsVenta,
        );
        await _asegurarColumnasParaAlterTable(
          'movimientos_stock',
          _columnasPostV1MovimientosStock,
        );
        await m.alterTable(TableMigration(productos));
        await m.alterTable(TableMigration(itemsVenta));
        await m.alterTable(TableMigration(movimientosStock));
        await _addColumna(
          'categorias',
          'orden',
          () => m.addColumn(categorias, categorias.orden),
        );
        await _crearTabla(
          'carritos_pausados',
          () => m.createTable(carritosPausados),
        );
        await _instalarEsquemaSync();
      }
      // v5 -> v6 (Fase 4): costo histórico en ítems, proveedores y
      // vencimientos. No destructivo: columnas con default; el costo de
      // ítems viejos se rellena con el precio_costo ACTUAL del producto
      // (valor seguro: reportes históricos conservan sentido).
      if (oldVersion < 6) {
        final costoNueva = !await _columnaExiste(
          'items_venta',
          'costo_unitario',
        );
        await _addColumna(
          'items_venta',
          'costo_unitario',
          () => m.addColumn(itemsVenta, itemsVenta.costoUnitario),
        );
        await _addColumna(
          'productos',
          'proveedor_id',
          () => m.addColumn(productos, productos.proveedorId),
        );
        await _addColumna(
          'productos',
          'controla_vencimiento',
          () => m.addColumn(productos, productos.controlaVencimiento),
        );
        await _addColumna(
          'productos',
          'fecha_vencimiento',
          () => m.addColumn(productos, productos.fechaVencimiento),
        );
        await _crearTabla('proveedores', () => m.createTable(proveedores));
        // Backfill SOLO si la columna se agregó en esta ejecución: nunca
        // pisar costos congelados de ventas reales (histórico inmutable).
        if (costoNueva) {
          await m.database.customStatement(
            'UPDATE items_venta SET costo_unitario = COALESCE('
            '(SELECT precio_costo FROM productos '
            'WHERE productos.id = items_venta.producto_id), 0)',
          );
        }
        await _instalarEsquemaSync();
      }
      // v6 -> v7 (Fase 5): historial local del Asistente IA. No
      // destructivo: tabla nueva que nace vacía. ai_messages NO se
      // sincroniza (sin columnas de sync ni triggers), así que no se
      // llama a _instalarEsquemaSync para ella.
      if (oldVersion < 7) {
        await _crearTabla('ai_messages', () => m.createTable(aiMessages));
      }
    },
  );

  // =========================================================================
  // Helpers de migración idempotente (fix 01-ene-2027)
  // =========================================================================

  /// ¿Existe la columna [columna] en la tabla [tabla]? Fuente de verdad:
  /// `PRAGMA table_info` leído vía [customSelect] (tabla inexistente →
  /// sin filas → false). OJO: `customStatement` devuelve `Future<void>`
  /// (no expone filas), por eso aquí se usa `customSelect`.
  Future<bool> _columnaExiste(String tabla, String columna) async {
    final rows = await customSelect('PRAGMA table_info($tabla)').get();
    for (final row in rows) {
      if (row.data['name']?.toString() == columna) return true;
    }
    return false;
  }

  /// ¿Existe la tabla [tabla]?
  Future<bool> _tablaExiste(String tabla) async {
    final rows = await customSelect(
      "SELECT name FROM sqlite_master "
      "WHERE type = 'table' AND name = ?",
      variables: [Variable.withString(tabla)],
    ).get();
    return rows.isNotEmpty;
  }

  /// Agrega la columna (DDL de drift vía [agregar]) solo si todavía no
  /// existe. [tabla]/[columna] son los nombres SQL reales (snake_case),
  /// no los getters de Dart. Red de seguridad adicional: si a pesar del
  /// PRAGMA el ALTER chocara con una columna existente, se ignora.
  Future<void> _addColumna(
    String tabla,
    String columna,
    Future<void> Function() agregar,
  ) async {
    if (await _columnaExiste(tabla, columna)) return;
    try {
      await agregar();
    } catch (e) {
      if (e.toString().contains('duplicate column name')) return;
      rethrow;
    }
  }

  /// Columnas de sync (remote_id/updated_at/deleted_at) con tipos
  /// idénticos a los que genera drift (`text()` → TEXT,
  /// `dateTime()` → DATETIME): se agrega solo si falta. Nullable sin
  /// default (las filas existentes quedan en NULL hasta su primer cambio
  /// local).
  Future<void> _addColumnaSimple(String tabla, String columna) async {
    if (await _columnaExiste(tabla, columna)) return;
    final tipo = columna == 'updated_at' ? 'DATETIME' : 'TEXT';
    try {
      await customStatement('ALTER TABLE $tabla ADD COLUMN $columna $tipo');
    } catch (e) {
      if (e.toString().contains('duplicate column name')) return;
      rethrow;
    }
  }

  /// Crea la tabla (DDL de drift vía [crear]) solo si no existe.
  Future<void> _crearTabla(String tabla, Future<void> Function() crear) async {
    if (await _tablaExiste(tabla)) return;
    try {
      await crear();
    } catch (e) {
      if (e.toString().contains('already exists')) return;
      rethrow;
    }
  }

  /// Columnas agregadas a cada tabla DESPUÉS del esquema v1 (verificado
  /// contra el historial de git: sync v3, decimales/unidad v5,
  /// proveedor/vencimiento/costo Fase 4). El DDL es el valor por
  /// defecto definitivo: las NOT NULL nacen con su default y las
  /// nullable con NULL — drift las copia tal cual a la tabla nueva.
  static const List<(String, String)> _columnasPostV1Productos = [
    ('remote_id', 'TEXT'),
    ('deleted_at', 'DATETIME'),
    ("unidad_medida", "TEXT NOT NULL DEFAULT 'und'"),
    ('permite_decimales', 'INTEGER NOT NULL DEFAULT 0'),
    ('es_favorito', 'INTEGER NOT NULL DEFAULT 0'),
    ('proveedor_id', 'INTEGER'),
    ('controla_vencimiento', 'INTEGER NOT NULL DEFAULT 0'),
    ('fecha_vencimiento', 'DATETIME'),
  ];

  static const List<(String, String)> _columnasPostV1ItemsVenta = [
    ('remote_id', 'TEXT'),
    ('updated_at', 'DATETIME'),
    ('deleted_at', 'DATETIME'),
    ('costo_unitario', 'REAL NOT NULL DEFAULT 0'),
  ];

  static const List<(String, String)> _columnasPostV1MovimientosStock = [
    ('remote_id', 'TEXT'),
    ('updated_at', 'DATETIME'),
    ('deleted_at', 'DATETIME'),
  ];

  /// Asegura que la tabla tenga todas las columnas de [columnas] antes
  /// de un `alterTable` (reconstrucción). Lee con `PRAGMA table_info`
  /// las que faltan y las agrega con su DDL; las ya existentes se
  /// ignoran. Así el INSERT..SELECT de drift —que referencia TODAS las
  /// columnas de la clase actual— nunca encuentra una columna ausente,
  /// venga la tabla vieja de la versión que venga.
  Future<void> _asegurarColumnasParaAlterTable(
    String tabla,
    List<(String, String)> columnas,
  ) async {
    for (final (col, ddl) in columnas) {
      if (await _columnaExiste(tabla, col)) continue;
      await customStatement('ALTER TABLE $tabla ADD COLUMN $col $ddl');
    }
  }

  /// Índices unique de remote_id + triggers de cola para las tablas
  /// sincronizables.
  ///
  /// FIX 01-ene-2027 (`no such table: main.proveedores`): solo instala
  /// el esquema de las tablas que YA EXISTEN en `sqlite_master`. Los
  /// bloques de migración corren en orden de versión: en el bloque v4
  /// todavía no existen `carritos_pausados` (v5) ni `proveedores` (v6),
  /// y crear su índice/trigger estallaba. Cada bloque que crea tablas
  /// vuelve a llamar este método, así que sus triggers se instalan en
  /// ese momento. Además corre en `beforeOpen` (cada apertura) como red
  /// de reparación de estados parciales.
  ///
  /// OJO (verificado en el .g.dart generado): Drift snake_case-iza tanto
  /// los nombres de TABLA ('ItemsVenta' → 'items_venta', 'SyncQueue' →
  /// 'sync_queue') como los de COLUMNA ('remoteId' → 'remote_id',
  /// 'codigoBarras' → 'codigo_barras'). Todo SQL crudo debe usar los
  /// nombres snake_case del esquema real, NO los getters de Dart.
  Future<void> _instalarEsquemaSync() async {
    for (final (t, pk) in _syncTables) {
      if (!await _tablaExiste(t)) continue;
      for (final sql in _syncSchemaSqlPara(t, pk)) {
        // Una sentencia por llamada (customStatement ejecuta SQL crudo).
        await customStatement(sql);
      }
    }
  }

  /// (tabla local exacta en snake_case, columna PK local) de las tablas
  /// sincronizables — nombres reales del esquema que genera Drift.
  static const List<(String, String)> _syncTables = [
    ('configuracion', 'clave'),
    ('categorias', 'id'),
    ('proveedores', 'id'),
    ('productos', 'id'),
    ('clientes', 'id'),
    ('metodos_pago', 'id'),
    ('cajas', 'id'),
    ('gastos_caja', 'id'),
    ('ventas', 'id'),
    ('items_venta', 'id'),
    ('pagos_venta', 'id'),
    ('fiados_creditos', 'id'),
    ('movimientos_stock', 'id'),
    ('corte_caja', 'id'),
    ('carritos_pausados', 'id'),
  ];

  /// SQL de índices + triggers de la cola de sync.
  ///
  /// Reglas de los triggers (diseño anti-bucle, Paso 28):
  /// * INSERT: encola solo si `remoteId IS NULL` (los INSERT del pull ya
  ///   vienen con remoteId → no re-encolan).
  /// * UPDATE: encola solo si `remoteId` NO cambió (el backfill de uuid
  ///   durante el push no re-encola) y sella `updatedAt` (segundos unix,
  ///   el formato que Drift lee/escribe por defecto para DateTime).
  /// * DELETE: encola la operación 'delete' (el push la convierte en
  ///   tombstone remoto; localmente la fila ya no existe).
  /// * La bandera `applying` (SyncMeta) bloquea TODOS los triggers durante
  ///   la aplicación del pull → las filas traídas de la nube no re-encolan
  ///   cambios (evita el bucle pull→push→pull infinito).
  /// Esquema de sync (índice unique + triggers ins/upd/del) de UNA
  /// tabla: [t] = nombre SQL snake_case, [pk] = columna PK local.
  static List<String> _syncSchemaSqlPara(String t, String pk) {
    const guard =
        "(SELECT value FROM sync_meta WHERE key = 'applying') IS NOT '1'";
    const millis = "CAST(strftime('%s','now') AS INTEGER) * 1000";
    return [
      'CREATE UNIQUE INDEX IF NOT EXISTS ux_sync_${t}_remote_id ON $t(remote_id)',
      "CREATE TRIGGER IF NOT EXISTS trg_sync_${t}_ins AFTER INSERT ON $t\n"
          'WHEN NEW.remote_id IS NULL AND $guard\n'
          'BEGIN\n'
          "  INSERT INTO sync_queue(tabla, record_id, operation, remote_id, created_at, attempts)\n"
          "  VALUES ('$t', CAST(NEW.$pk AS TEXT), 'insert', NEW.remote_id, $millis, 0);\n"
          'END',
      "CREATE TRIGGER IF NOT EXISTS trg_sync_${t}_upd AFTER UPDATE ON $t\n"
          'WHEN NEW.remote_id IS OLD.remote_id AND $guard\n'
          'BEGIN\n'
          "  INSERT INTO sync_queue(tabla, record_id, operation, remote_id, created_at, attempts)\n"
          "  VALUES ('$t', CAST(NEW.$pk AS TEXT), 'update', NEW.remote_id, $millis, 0);\n"
          '  UPDATE $t SET updated_at = CAST(strftime(\'%s\',\'now\') AS INTEGER) '
          'WHERE $pk = NEW.$pk;\n'
          'END',
      "CREATE TRIGGER IF NOT EXISTS trg_sync_${t}_del AFTER DELETE ON $t\n"
          'WHEN $guard\n'
          'BEGIN\n'
          "  INSERT INTO sync_queue(tabla, record_id, operation, remote_id, created_at, attempts)\n"
          "  VALUES ('$t', CAST(OLD.$pk AS TEXT), 'delete', OLD.remote_id, $millis, 0);\n"
          'END',
    ];
  }
}

/// Ruta del archivo SQLite de la app (fuente única para conexión y backup).
Future<File> flujoDatabaseFile() async {
  final dbFolder = await getApplicationDocumentsDirectory();
  return File(p.join(dbFolder.path, 'fluxo_go.db'));
}

DatabaseConnection _openConnection() {
  return DatabaseConnection(
    LazyDatabase(() async {
      return NativeDatabase(await flujoDatabaseFile());
    }),
  );
}
