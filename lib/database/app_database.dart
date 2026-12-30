import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';
import 'dart:io';

part 'app_database.g.dart';

// =============================================================================
// TABLAS
// =============================================================================

class Categorias extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nombre => text().withLength(min: 1, max: 100)();
  TextColumn? get colorHex => text();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().clientDefault(() => DateTime.now())();
}

class Productos extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get codigoBarras => text().unique()();
  TextColumn get nombre => text().withLength(min: 1, max: 200)();
  TextColumn? get descripcion => text();
  RealColumn get precioCosto => real().withDefault(const Constant(0))();
  RealColumn get precioVenta => real().withDefault(const Constant(0))();
  IntColumn get stockActual => integer().withDefault(const Constant(0))();
  IntColumn get stockMinimo => integer().withDefault(const Constant(0))();
  IntColumn? get categoriaId => integer().references(Categorias, #id);
  TextColumn get unidad => text().withDefault(const Constant('und'))();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().clientDefault(() => DateTime.now())();
  DateTimeColumn get updatedAt => dateTime().clientDefault(() => DateTime.now())();
}

class Configuracion extends Table {
  TextColumn get clave => text()();
  TextColumn get valor => text()();
  @override
  Set<Column> get primaryKey => {clave};
}

class Usuarios extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get username => text().unique()();
  TextColumn get rol => text().withDefault(const Constant('cajero'))();
  TextColumn get pinHash => text()();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().clientDefault(() => DateTime.now())();
}

class Cajas extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nombre => text()();
  TextColumn get estado => text().withDefault(const Constant('abierta'))();
  RealColumn get saldoInicial => real().withDefault(const Constant(0))();
  RealColumn get saldoActual => real().withDefault(const Constant(0))();
  IntColumn get usuarioId => integer().references(Usuarios, #id)();
  DateTimeColumn? get fechaApertura => dateTime();
  DateTimeColumn? get fechaCierre => dateTime();
}

class Clientes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nombre => text().withLength(min: 1, max: 200)();
  TextColumn? get telefono => text(); // NULL permitido, sin UNIQUE estricto
  TextColumn? get direccion => text();
  RealColumn get creditoDisponible => real().withDefault(const Constant(0))();
  RealColumn get deudaTotal => real().withDefault(const Constant(0))();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().clientDefault(() => DateTime.now())();
}

class MetodosPago extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get codigo => text().unique()(); // efectivo, yape, plin, tarjeta, transferencia, fiado, mixto
  TextColumn get nombre => text()();
  BoolColumn get requiereReferencia => boolean().withDefault(const Constant(false))();
  BoolColumn get afectaCajaFisica => boolean().withDefault(const Constant(true))();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();
}

class Ventas extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get folio => text().unique()();
  TextColumn get tipo => text(); // venta | fiado
  IntColumn? get clienteId => integer().references(Clientes, #id);
  IntColumn get cajaId => integer().references(Cajas, #id)();
  IntColumn get usuarioId => integer().references(Usuarios, #id)();
  RealColumn get subtotal => real().withDefault(const Constant(0))();
  RealColumn get descuento => real().withDefault(const Constant(0))();
  RealColumn get impuesto => real().withDefault(const Constant(0))();
  RealColumn get total => real().withDefault(const Constant(0))();
  TextColumn get metodoPago => text(); // efectivo | yape | plin | tarjeta | transferencia | fiado | mixto

  // === AJUSTE OBLIGATORIO ===
  RealColumn get montoPagado => real().withDefault(const Constant(0))();
  RealColumn get saldoPendiente => real().withDefault(const Constant(0))();
  RealColumn get vuelto => real().withDefault(const Constant(0))();

  TextColumn get estado => text().withDefault(const Constant('completada'))();
  BoolColumn get sincronizado => boolean().withDefault(const Constant(false))();
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();
}

class ItemsVenta extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get ventaId => integer().references(Ventas, #id)();
  IntColumn get productoId => integer().references(Productos, #id)();
  TextColumn get codigoBarrasSnapshot => text()();
  TextColumn get nombreSnapshot => text()();
  RealColumn get precioUnitario => real().withDefault(const Constant(0))();
  IntColumn get cantidad => integer().withDefault(const Constant(1))();
  RealColumn get subtotal => real().withDefault(const Constant(0))();
  RealColumn get descuentoLinea => real().withDefault(const Constant(0))();
  BoolColumn get stockNegativo => boolean().withDefault(const Constant(false))(); // alerta visual, no bloquea
}

class PagosVenta extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get ventaId => integer().references(Ventas, #id)();
  TextColumn get metodoCodigo => text(); // referencia a MetodosPago.codigo
  RealColumn get monto => real().withDefault(const Constant(0))();
  RealColumn get montoRecibido => real().withDefault(const Constant(0))();
  RealColumn get vuelto => real().withDefault(const Constant(0))();
  TextColumn? get referencia => text();
  TextColumn? get comprobanteRuta => text();
  TextColumn get estadoVerificacion => text().withDefault(const Constant('pendiente'))(); // pendiente | verificado | rechazado
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();
}

class FiadosCreditos extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get clienteId => integer().references(Clientes, #id)();
  IntColumn? get ventaId => integer().references(Ventas, #id);
  RealColumn get monto => real().withDefault(const Constant(0))();
  RealColumn get montoPagado => real().withDefault(const Constant(0))();
  RealColumn get saldo => real().withDefault(const Constant(0))();
  TextColumn get estado => text().withDefault(const Constant('pendiente'))(); // pendiente | parcial | pagado | anulado
  DateTimeColumn? get fechaVencimiento => dateTime();
  TextColumn? get notas => text();
}

class MovimientosStock extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productoId => integer().references(Productos, #id)();
  TextColumn get tipo => text(); // entrada | salida | ajuste | venta | devolucion
  IntColumn get cantidad => integer()();
  IntColumn get stockAnterior => integer()();
  IntColumn get stockNuevo => integer()();
  TextColumn get motivo => text()();
  IntColumn? get referenciaId => integer();
  IntColumn get usuarioId => integer().references(Usuarios, #id)();
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();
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

  TextColumn get estado => text().withDefault(const Constant('pendiente'))(); // pendiente | cuadrado | desajustado
  IntColumn get usuarioId => integer().references(Usuarios, #id)();
}

class Backups extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nombreArchivo => text()();
  TextColumn get ruta => text()();
  TextColumn get tipo => text(); // exportar | importar
  IntColumn get tamano => integer()();
  TextColumn get checksum => text()();
  DateTimeColumn get fecha => dateTime().clientDefault(() => DateTime.now())();
}

// =============================================================================
// BASE DE DATOS
// =============================================================================

@DriftDatabase(tables: [
  Categorias,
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
  Backups,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
    beforeOpen: (OpeningDetails details) async {
      if (details.wasCreated) {
        await _seedInitialData(details.queryExecutor);
      }
    },
  );

  @override
  DatabaseConnection get connection => _openConnection();
}

DatabaseConnection _openConnection() {
  return DatabaseConnection(LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'fluxo_go.db'));

    // Workaround para Android: evitar problemas de bloqueo de archivo.
    if (Platform.isAndroid) {
      await applyWorkaroundToOpenSqliteFromMainIsolate();
    }

    return SqliteVm(file);
  }));
}

Future<void> _seedInitialData(QueryExecutor ex) async {
  // Métodos de pago por defecto — seed idempotente: solo inserta si no existe.
  await ex.customStatement('''
    INSERT INTO metodos_pago (codigo, nombre, requiere_referencia, afecta_caja_fisica, activo)
    SELECT 'efectivo', 'Efectivo', 0, 1, 1
    WHERE NOT EXISTS (SELECT 1 FROM metodos_pago WHERE codigo = 'efectivo');
  ''');
  await ex.customStatement('''
    INSERT INTO metodos_pago (codigo, nombre, requiere_referencia, afecta_caja_fisica, activo)
    SELECT 'yape', 'Yape', 1, 0, 1
    WHERE NOT EXISTS (SELECT 1 FROM metodos_pago WHERE codigo = 'yape');
  ''');
  await ex.customStatement('''
    INSERT INTO metodos_pago (codigo, nombre, requiere_referencia, afecta_caja_fisica, activo)
    SELECT 'plin', 'Plin', 1, 0, 1
    WHERE NOT EXISTS (SELECT 1 FROM metodos_pago WHERE codigo = 'plin');
  ''');
  await ex.customStatement('''
    INSERT INTO metodos_pago (codigo, nombre, requiere_referencia, afecta_caja_fisica, activo)
    SELECT 'tarjeta', 'Tarjeta', 0, 0, 1
    WHERE NOT EXISTS (SELECT 1 FROM metodos_pago WHERE codigo = 'tarjeta');
  ''');
  await ex.customStatement('''
    INSERT INTO metodos_pago (codigo, nombre, requiere_referencia, afecta_caja_fisica, activo)
    SELECT 'transferencia', 'Transferencia', 1, 0, 1
    WHERE NOT EXISTS (SELECT 1 FROM metodos_pago WHERE codigo = 'transferencia');
  ''');
  await ex.customStatement('''
    INSERT INTO metodos_pago (codigo, nombre, requiere_referencia, afecta_caja_fisica, activo)
    SELECT 'fiado', 'Fiado / Credito', 0, 0, 1
    WHERE NOT EXISTS (SELECT 1 FROM metodos_pago WHERE codigo = 'fiado');
  ''');
  await ex.customStatement('''
    INSERT INTO metodos_pago (codigo, nombre, requiere_referencia, afecta_caja_fisica, activo)
    SELECT 'mixto', 'Mixto', 0, 0, 1
    WHERE NOT EXISTS (SELECT 1 FROM metodos_pago WHERE codigo = 'mixto');
  ''');

  // Usuario admin por defecto (PIN hash placeholder) — seed idempotente.
  await ex.customStatement('''
    INSERT INTO usuarios (username, rol, pin_hash, activo)
    SELECT 'admin', 'cajero', 'pbkdf2_sha256\$placeholder', 1
    WHERE NOT EXISTS (SELECT 1 FROM usuarios WHERE username = 'admin');
  ''');
}
