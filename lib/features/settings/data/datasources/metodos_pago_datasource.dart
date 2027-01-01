import 'package:drift/drift.dart';

import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/settings/domain/entities/metodo_pago.dart';

/// Acceso local a los medios de pago configurables (Fase 2).
///
/// La siembra por defecto (Efectivo/Yape/Plin/Transferencia/Tarjeta) es
/// perezosa e idempotente (`insertOrIgnore` por código): no se hace en la
/// migración para no chocar con datos/tests existentes. Todos los cambios
/// encolan a `sync_queue` solos (triggers v4) y suben a Supabase.
class MetodosPagoDatasource {
  MetodosPagoDatasource(this._database);

  final db.AppDatabase _database;

  /// (codigo, nombre, grupo, requiereReferencia, afectaCajaFisica, orden, predeterminado)
  static const List<(String, String, String, bool, bool, int, bool)> _defaults =
      [
        ('efectivo', 'Efectivo', 'efectivo', false, true, 0, true),
        ('yape', 'Yape', 'digital', true, false, 1, false),
        ('plin', 'Plin', 'digital', true, false, 2, false),
        (
          'transferencia',
          'Transferencia',
          'transferencia',
          true,
          false,
          3,
          false,
        ),
        ('tarjeta', 'Tarjeta', 'tarjeta', false, false, 4, false),
      ];

  /// Inserta los medios por defecto que falten (sin pisar los existentes).
  Future<void> asegurarDefaults() async {
    for (final (codigo, nombre, grupo, reqRef, afecta, orden, pred)
        in _defaults) {
      await _database
          .into(_database.metodosPago)
          .insert(
            db.MetodosPagoCompanion(
              codigo: Value(codigo),
              nombre: Value(nombre),
              grupo: Value(grupo),
              requiereReferencia: Value(reqRef),
              afectaCajaFisica: Value(afecta),
              orden: Value(orden),
              esPredeterminado: Value(pred),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  /// Todos los medios ordenados (defaults asegurados antes de leer).
  Future<List<MetodoPago>> listar() async {
    await asegurarDefaults();
    final rows =
        await (_database.select(_database.metodosPago)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm.asc(t.orden),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();
    return rows.map(_toEntity).toList();
  }

  /// Busca un medio por su código estable (null si no existe).
  Future<MetodoPago?> porCodigo(String codigo) async {
    await asegurarDefaults();
    final row =
        await (_database.select(_database.metodosPago)
              ..where((t) => t.codigo.equals(codigo) & t.deletedAt.isNull()))
            .getSingleOrNull();
    return row == null ? null : _toEntity(row);
  }

  /// Crea un medio nuevo con código único derivado del nombre.
  Future<MetodoPago> crear({
    required String nombre,
    required String grupo,
    bool requiereReferencia = false,
    bool afectaCajaFisica = false,
  }) async {
    await asegurarDefaults();
    final nombreLimpio = nombre.trim();
    if (nombreLimpio.isEmpty) {
      throw ValidationException('Escribe el nombre del medio de pago.');
    }
    final existentes = await (_database.select(
      _database.metodosPago,
    )..where((t) => t.deletedAt.isNull())).get();
    final codigos = existentes.map((r) => r.codigo).toSet();
    var codigo = _slug(nombreLimpio);
    var sufijo = 2;
    final base = codigo;
    while (codigos.contains(codigo)) {
      codigo = '${base}_$sufijo';
      sufijo++;
    }
    final maxOrden = existentes.fold<int>(
      0,
      (m, r) => r.orden > m ? r.orden : m,
    );
    final id = await _database
        .into(_database.metodosPago)
        .insert(
          db.MetodosPagoCompanion(
            codigo: Value(codigo),
            nombre: Value(nombreLimpio),
            grupo: Value(grupo),
            requiereReferencia: Value(requiereReferencia),
            afectaCajaFisica: Value(afectaCajaFisica),
            orden: Value(maxOrden + 1),
          ),
        );
    final row = await (_database.select(
      _database.metodosPago,
    )..where((t) => t.id.equals(id))).getSingle();
    return _toEntity(row);
  }

  /// Actualiza campos editables (solo los no-null).
  Future<void> actualizar(
    int id, {
    String? nombre,
    String? grupo,
    bool? activo,
    bool? requiereReferencia,
    bool? afectaCajaFisica,
  }) async {
    await (_database.update(
      _database.metodosPago,
    )..where((t) => t.id.equals(id))).write(
      db.MetodosPagoCompanion(
        nombre: nombre == null ? const Value.absent() : Value(nombre.trim()),
        grupo: grupo == null ? const Value.absent() : Value(grupo),
        activo: activo == null ? const Value.absent() : Value(activo),
        requiereReferencia: requiereReferencia == null
            ? const Value.absent()
            : Value(requiereReferencia),
        afectaCajaFisica: afectaCajaFisica == null
            ? const Value.absent()
            : Value(afectaCajaFisica),
      ),
    );
  }

  /// Marca un único medio como predeterminado (limpia los demás).
  Future<void> marcarPredeterminado(int id) async {
    await _database.transaction(() async {
      await (_database.update(_database.metodosPago))
          .write(const db.MetodosPagoCompanion(esPredeterminado: Value(false)));
      await (_database.update(_database.metodosPago)
            ..where((t) => t.id.equals(id)))
          .write(const db.MetodosPagoCompanion(esPredeterminado: Value(true)));
    });
  }

  /// Sube/baja el medio un lugar en el orden (intercambia `orden`).
  Future<void> mover(int id, int direccion) async {
    final lista = await listar();
    final idx = lista.indexWhere((m) => m.id == id);
    if (idx < 0) return;
    final destino = idx + direccion;
    if (destino < 0 || destino >= lista.length) return;
    final a = lista[idx];
    final b = lista[destino];
    await (_database.update(_database.metodosPago)
          ..where((t) => t.id.equals(a.id!)))
        .write(db.MetodosPagoCompanion(orden: Value(b.orden)));
    await (_database.update(_database.metodosPago)
          ..where((t) => t.id.equals(b.id!)))
        .write(db.MetodosPagoCompanion(orden: Value(a.orden)));
  }

  static String _slug(String texto) {
    const mapa = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
      'Á': 'a',
      'É': 'e',
      'Í': 'i',
      'Ó': 'o',
      'Ú': 'u',
      'Ü': 'u',
      'Ñ': 'n',
    };
    var out = '';
    for (final ch in texto.toLowerCase().split('')) {
      out += mapa[ch] ?? ch;
    }
    out = out.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    out = out.replaceAll(RegExp(r'^_+|_+$'), '');
    return out.isEmpty ? 'metodo' : out;
  }

  MetodoPago _toEntity(db.MetodosPagoData row) {
    return MetodoPago(
      id: row.id,
      codigo: row.codigo,
      nombre: row.nombre,
      grupo: row.grupo,
      requiereReferencia: row.requiereReferencia,
      afectaCajaFisica: row.afectaCajaFisica,
      activo: row.activo,
      orden: row.orden,
      esPredeterminado: row.esPredeterminado,
    );
  }
}
