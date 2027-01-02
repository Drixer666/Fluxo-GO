import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/auth/domain/repositories/auth_repository.dart';
import 'package:fluxo_go/features/sync/data/datasources/supabase_sync_datasource.dart';
import 'package:fluxo_go/features/sync/domain/entities/estado_sync.dart';
import 'package:fluxo_go/features/sync/domain/repositories/sync_repository.dart';
import 'package:fluxo_go/licencia/dominio/licencia_guard.dart';

/// Motor de sincronización offline-first (Paso 28).
///
/// Drift/SQLite es la fuente principal; Supabase la réplica del dueño.
/// Flujo de un ciclo: PUSH (cola de triggers → upsert por lotes en el
/// orden de llaves foráneas, con backfill de uuid y tombstones) + PULL
/// incremental (páginas por `updated_at > last_sync_at`, aplicadas con
/// la bandera `applying` activa para NO re-encolar cambios). Mutex
/// interno: nunca hay dos ciclos paralelos.
class SyncRepositoryImpl implements SyncRepository {
  SyncRepositoryImpl(this._database, this._auth);

  final db.AppDatabase _database;
  final AuthRepository _auth;

  SupabaseSyncDatasource? _dsLazy;
  SupabaseSyncDatasource get _ds =>
      _dsLazy ??= SupabaseSyncDatasource(Supabase.instance.client);

  final StreamController<EstadoSync> _estados =
      StreamController<EstadoSync>.broadcast();
  final Uuid _uuid = const Uuid();

  EstadoSync _estado = const EstadoSync();
  DateTime? _ultimaSync;
  bool _sincronizando = false;

  static const int _lote = 200;
  static const int _pagina = 500;

  String _keySync(String userId) => 'sync_last_sync_at_$userId';

  @override
  Stream<EstadoSync> get estados => _estados.stream;

  @override
  DateTime? get ultimaSync => _ultimaSync;

  @override
  Future<int> pendientesCount() async {
    final rows = await _database
        .customSelect('SELECT COUNT(*) AS n FROM sync_queue')
        .get();
    return rows.isEmpty ? 0 : (rows.first.data['n'] as int? ?? 0);
  }

  // =========================================================================
  // Ciclo completo
  // =========================================================================

  @override
  Future<EstadoSync> sincronizar() async {
    if (!SupabaseConfig.isConfigured) {
      await _emitir(estado: EstadoSyncEnum.noConfigurado);
      return _estado;
    }
    final userId = _auth.userIdActual;
    if (userId == null) {
      await _emitir(estado: EstadoSyncEnum.sinSesion);
      return _estado;
    }
    if (_sincronizando) return _estado; // mutex: ya hay un ciclo activo
    _sincronizando = true;
    try {
      await _cargarUltimaSync(userId);
      await _emitir(estado: EstadoSyncEnum.sincronizando);
      final inicio = DateTime.now();
      // Licencia vencida / solo lectura: no se intenta subir la cola
      // (instrucciones §4). El pull de lectura sí continúa.
      if (LicenciaGuard.instance.soloLectura) {
        debugPrint('Sync: push omitido — licencia en modo solo lectura.');
      } else {
        await _push(userId);
      }
      await _pull(userId);
      await _guardarUltimaSync(userId, inicio);
      await _emitir(estado: EstadoSyncEnum.sincronizado);
      return _estado;
    } catch (e) {
      debugPrint('SyncRepository: ciclo falló: $e');
      // Rechazo RLS por licencia vencida (Postgres 42501 / RLS): el servidor
      // confirma que la escritura está bloqueada. Marcamos solo lectura para
      // que los repositorios locales frenen y los próximos ciclos no reintenten
      // el push en bucle (el pull sigue).
      final s = '$e';
      if (s.contains('42501') ||
          s.contains('row-level security') ||
          s.contains('permission denied')) {
        LicenciaGuard.instance.actualizar(
          soloLectura: true,
          motivo: 'La nube rechazó la escritura: licencia vencida.',
        );
      }
      await _emitir(estado: EstadoSyncEnum.error, error: _resumenError(e));
      return _estado;
    } finally {
      _sincronizando = false;
    }
  }

  // =========================================================================
  // PUSH (local → Supabase), orden de llaves foráneas
  // =========================================================================

  Future<void> _push(String userId) async {
    // Mapas padre: id local → uuid remoto (los padres se cargan antes;
    // los backfill de este ciclo se agregan sobre la marcha).
    final mapasFk = <String, Map<String, String>>{};
    for (final padre in SupabaseSyncDatasource.padres) {
      mapasFk[padre] = await _mapaRemoteId(padre);
    }
    String? fkRemota(String padre, Object idLocal) =>
        mapasFk[padre]?[idLocal.toString()];

    for (final tabla in SupabaseSyncDatasource.ordenPush) {
      final entradas =
          await (_database.select(_database.syncQueue)
                ..where((q) => q.tabla.equals(tabla))
                ..orderBy([(q) => OrderingTerm.asc(q.id)])
                ..limit(_lote))
              .get();
      if (entradas.isEmpty) continue;

      final insUpd = entradas.where((e) => e.operation != 'delete').toList();
      final dels = entradas.where((e) => e.operation == 'delete').toList();
      final procesadas = <int>[];

      try {
        if (insUpd.isNotEmpty) {
          final filas = <Map<String, Object?>>[];
          final backfills = <(String, String)>[]; // (recordId, uuid nuevo)
          final enviados = <int>[];
          for (final e in insUpd) {
            final row = await _leerFilaLocal(tabla, e.recordId);
            if (row == null) {
              // La fila ya no existe localmente: la entrada insert/update
              // es obselta (el tombstone 'delete' viaja aparte con su
              // propio remoteId capturado al borrar).
              procesadas.add(e.id);
              continue;
            }
            var remoteId = row['remote_id'] as String?;
            if (remoteId == null || remoteId.isEmpty) {
              remoteId = _uuid.v4();
              backfills.add((e.recordId, remoteId));
            }
            final remota = _ds.filaARemota(tabla, row, userId, fkRemota);
            if (remota == null) continue; // padre no listo: sigue en cola
            remota['id'] = remoteId;
            if (tabla == 'configuracion') remota['clave'] = row['clave'];
            filas.add(remota);
            enviados.add(e.id);
          }
          for (final chunk in _pedazos(filas, _lote)) {
            await _ds.upsertLote(tabla, chunk);
          }
          // Backfill del uuid local (el trigger UPDATE no re-encola:
          // cambia remoteId, y su WHEN exige que NO cambie).
          for (final (recordId, uuid) in backfills) {
            await _backfillRemoteId(tabla, recordId, uuid);
            mapasFk[tabla]?[recordId] = uuid;
          }
          procesadas.addAll(enviados);
        }
        for (final e in dels) {
          final rid = e.remoteId;
          if (rid != null && rid.isNotEmpty) {
            await _ds.tombstone(tabla, rid);
          }
          // Sin remoteId: nunca llegó a la nube → nada que tombstones.
          procesadas.add(e.id);
        }
        if (procesadas.isNotEmpty) await _borrarEntradas(procesadas);
      } catch (e) {
        final todos = [...insUpd, ...dels].map((e) => e.id).toList();
        await _marcarFallidas(todos, '$e');
        rethrow; // aborta el ciclo; los pendientes se reintentan luego
      }
    }
  }

  // =========================================================================
  // PULL incremental (Supabase → local), mismo orden de llaves
  // =========================================================================

  Future<void> _pull(String userId) async {
    final since = _ultimaSync ?? DateTime.fromMillisecondsSinceEpoch(0);
    // Mapas inversos: uuid remoto → id local (se extienden al insertar).
    final mapasInv = <String, Map<String, int>>{};
    for (final padre in SupabaseSyncDatasource.padres) {
      mapasInv[padre] = await _mapaInverso(padre);
    }
    int? fkLocal(String padre, String uuidRemoto) =>
        mapasInv[padre]?[uuidRemoto];

    // Bandera applying: los triggers NO encolan mientras se aplican
    // filas traídas de la nube (evita el bucle pull→push→pull).
    await _database.customStatement(
      "INSERT OR REPLACE INTO sync_meta(key, value) VALUES ('applying', '1')",
    );
    try {
      for (final tabla in SupabaseSyncDatasource.ordenPush) {
        var desde = 0;
        while (true) {
          final paginaRows = await _ds.pagina(
            tabla,
            since,
            desde,
            desde + _pagina - 1,
          );
          if (paginaRows.isEmpty) break;
          for (final filaRemota in paginaRows) {
            await _aplicarFila(tabla, filaRemota, fkLocal, mapasInv);
          }
          if (paginaRows.length < _pagina) break;
          desde += _pagina;
        }
      }
    } finally {
      await _database.customStatement(
        "DELETE FROM sync_meta WHERE key = 'applying'",
      );
    }
    // Las escrituras crudo no marcan tablas de Drift: avisar para que
    // cualquier stream query se refresque.
    _database.markTablesUpdated(_database.allTables);
  }

  Future<void> _aplicarFila(
    String tabla,
    Map<String, Object?> filaRemota,
    int? Function(String padre, String uuidRemoto) fkLocal,
    Map<String, Map<String, int>> mapasInv,
  ) async {
    final remoteId = filaRemota['id'] as String?;
    if (remoteId == null) return;
    final claveRemota = tabla == 'configuracion'
        ? filaRemota['clave'] as String?
        : null;

    final pkLocal = await _buscarLocal(tabla, remoteId, claveRemota);
    final tombstone = filaRemota['deleted_at'] != null;

    if (tombstone) {
      // Borrado lógico remoto → borrado físico local (la bandera
      // applying evita re-encolar). Las lecturas locales quedan limpias
      // sin necesidad de filtrar deletedAt en cada repositorio.
      if (pkLocal != null) {
        await _borrarLocal(tabla, pkLocal);
        mapasInv[tabla]?.remove(remoteId);
      }
      return;
    }

    final valores = _ds.filaALocal(tabla, filaRemota, fkLocal);
    if (valores == null) return; // FK sin resolver: omitir este ciclo
    if (tabla == 'configuracion' && claveRemota != null) {
      valores['clave'] = claveRemota;
    }
    final updatedAt = filaRemota['updated_at'] == null
        ? DateTime.now()
        : DateTime.parse(filaRemota['updated_at'] as String);

    if (pkLocal == null) {
      final nuevoId = await _insertarLocal(tabla, valores, remoteId, updatedAt);
      if (nuevoId != null) mapasInv[tabla]?[remoteId] = nuevoId;
    } else {
      await _actualizarLocal(tabla, pkLocal, valores, remoteId, updatedAt);
      if (pkLocal is int) mapasInv[tabla]?[remoteId] = pkLocal;
    }
  }

  // =========================================================================
  // Vinculación inicial
  // =========================================================================

  @override
  Future<ModoVinculacion> modoVinculacion() async {
    if (!SupabaseConfig.isConfigured) return ModoVinculacion.noRequerida;
    final userId = _auth.userIdActual;
    if (userId == null) return ModoVinculacion.noRequerida;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(_keySync(userId))) {
      return ModoVinculacion.noRequerida; // ya hubo un ciclo previo
    }
    if (!await _datosLocalesExistentes()) {
      return ModoVinculacion.pullAutomatico; // Drift vacío: la nube manda
    }
    return ModoVinculacion.confirmarSubida;
  }

  @override
  Future<void> vincular({required bool subirLocales}) async {
    final userId = _auth.userIdActual;
    if (userId == null) return;
    if (subirLocales) {
      // Encola TODO lo local sin remoteId (las filas existentes al
      // activar el sync nunca pasaron por los triggers).
      for (final t in SupabaseSyncDatasource.ordenPush) {
        final pk = SupabaseSyncDatasource.pkLocal(t);
        await _database.customStatement(
          'INSERT INTO sync_queue(tabla, record_id, operation, remote_id, '
          'created_at, attempts) '
          "SELECT '$t', CAST($pk AS TEXT), 'insert', remote_id, "
          "CAST(strftime('%s','now') AS INTEGER) * 1000, 0 "
          'FROM "$t" WHERE remote_id IS NULL',
        );
      }
    } else {
      // Pull completo: last_sync al inicio de los tiempos.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keySync(userId),
        DateTime.fromMillisecondsSinceEpoch(0).toUtc().toIso8601String(),
      );
    }
    await sincronizar();
  }

  @override
  Future<void> marcarSinConexion() =>
      _emitir(estado: EstadoSyncEnum.sinConexion);

  @override
  Future<void> marcarVinculacionPendiente() => _emitir(vinculacion: true);

  // =========================================================================
  // Limpieza al cerrar sesión
  // =========================================================================

  @override
  Future<void> limpiarTodoLocal() async {
    await _database.customStatement(
      "INSERT OR REPLACE INTO sync_meta(key, value) VALUES ('applying', '1')",
    );
    try {
      for (final t in SupabaseSyncDatasource.ordenPush) {
        await _database.customStatement('DELETE FROM "$t"');
      }
      await _database.customStatement('DELETE FROM sync_queue');
    } finally {
      await _database.customStatement(
        "DELETE FROM sync_meta WHERE key = 'applying'",
      );
    }
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs
        .getKeys()
        .where((k) => k.startsWith('sync_last_sync_at'))
        .toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
    _ultimaSync = null;
    _database.markTablesUpdated(_database.allTables);
    await _emitir();
  }

  // =========================================================================
  // Helpers SQL locales (crudo parametrizado; nombres exactos de Drift)
  // =========================================================================

  Future<Map<String, Object?>?> _leerFilaLocal(
    String tabla,
    String recordId,
  ) async {
    final pk = SupabaseSyncDatasource.pkLocal(tabla);
    final esPkTexto = tabla == 'configuracion' || tabla == 'carritos_pausados';
    final rows = await _database
        .customSelect(
          'SELECT * FROM "$tabla" WHERE "$pk" = ?',
          variables: esPkTexto
              ? [Variable.withString(recordId)]
              : [Variable.withInt(int.parse(recordId))],
        )
        .get();
    if (rows.isEmpty) return null;
    return rows.first.data;
  }

  Future<Map<String, String>> _mapaRemoteId(String tabla) async {
    final pk = SupabaseSyncDatasource.pkLocal(tabla);
    final rows = await _database
        .customSelect(
          'SELECT "$pk" AS k, remote_id FROM "$tabla" WHERE remote_id IS NOT NULL',
        )
        .get();
    final out = <String, String>{};
    for (final r in rows) {
      final k = r.data['k'];
      final rid = r.data['remote_id'] as String?;
      if (k != null && rid != null) out['$k'] = rid;
    }
    return out;
  }

  Future<Map<String, int>> _mapaInverso(String tabla) async {
    final pk = SupabaseSyncDatasource.pkLocal(tabla);
    final rows = await _database
        .customSelect(
          'SELECT "$pk" AS k, remote_id FROM "$tabla" WHERE remote_id IS NOT NULL',
        )
        .get();
    final out = <String, int>{};
    for (final r in rows) {
      final k = r.data['k'];
      final rid = r.data['remote_id'] as String?;
      if (k is int && rid != null) out[rid] = k;
    }
    return out;
  }

  Future<Object?> _buscarLocal(
    String tabla,
    String remoteId,
    String? claveRemota,
  ) async {
    if (tabla == 'configuracion') {
      final rows = await _database
          .customSelect(
            'SELECT clave FROM configuracion WHERE remote_id = ? OR clave = ?',
            variables: [
              Variable.withString(remoteId),
              Variable.withString(claveRemota ?? ''),
            ],
          )
          .get();
      return rows.isEmpty ? null : rows.first.data['clave'] as String?;
    }
    final rows = await _database
        .customSelect(
          'SELECT id FROM "$tabla" WHERE remote_id = ?',
          variables: [Variable.withString(remoteId)],
        )
        .get();
    return rows.isEmpty ? null : rows.first.data['id'];
  }

  Future<void> _backfillRemoteId(
    String tabla,
    String recordId,
    String uuid,
  ) async {
    final pk = SupabaseSyncDatasource.pkLocal(tabla);
    final esPkTexto = tabla == 'configuracion' || tabla == 'carritos_pausados';
    final Object? arg = esPkTexto ? recordId : int.tryParse(recordId);
    if (arg == null) return;
    await _database.customStatement(
      'UPDATE "$tabla" SET remote_id = ? WHERE "$pk" = ?',
      [uuid, arg],
    );
  }

  Future<int?> _insertarLocal(
    String tabla,
    Map<String, Object?> valores,
    String remoteId,
    DateTime updatedAt,
  ) async {
    final spec = SupabaseSyncDatasource.specs[tabla]!;
    final cols = <String>[
      if (tabla == 'configuracion') 'clave',
      // PK texto uuid (Fase 3): la fila remota trae su propio id.
      if (tabla == 'carritos_pausados') 'id',
      ...spec.map((c) => c.$1),
      'remote_id',
      'updated_at',
    ];
    final args = <Object?>[
      if (tabla == 'configuracion') valores['clave'],
      if (tabla == 'carritos_pausados') remoteId,
      ...spec.map((c) => valores[c.$1]),
      remoteId,
      updatedAt,
    ];
    final placeholders = List.filled(cols.length, '?').join(', ');
    await _database.customStatement(
      'INSERT INTO "$tabla" (${cols.join(', ')}) VALUES ($placeholders)',
      args.map(_bind).toList(),
    );
    if (tabla == 'configuracion' || tabla == 'carritos_pausados') return null;
    final rows = await _database
        .customSelect('SELECT last_insert_rowid() AS id')
        .get();
    return rows.first.data['id'] as int?;
  }

  Future<void> _actualizarLocal(
    String tabla,
    Object pkLocal,
    Map<String, Object?> valores,
    String remoteId,
    DateTime updatedAt,
  ) async {
    final spec = SupabaseSyncDatasource.specs[tabla]!;
    final pk = SupabaseSyncDatasource.pkLocal(tabla);
    final sets = <String>[
      ...spec.map((c) => '${c.$1} = ?'),
      'remote_id = ?',
      'updated_at = ?',
    ];
    final args = <Object?>[
      ...spec.map((c) => valores[c.$1]),
      remoteId,
      updatedAt,
      pkLocal,
    ];
    await _database.customStatement(
      'UPDATE "$tabla" SET ${sets.join(', ')} WHERE "$pk" = ?',
      args.map(_bind).toList(),
    );
  }

  Future<void> _borrarLocal(String tabla, Object pkLocal) async {
    final pk = SupabaseSyncDatasource.pkLocal(tabla);
    await _database.customStatement('DELETE FROM "$tabla" WHERE "$pk" = ?', [
      pkLocal,
    ]);
  }

  Future<void> _borrarEntradas(List<int> ids) async {
    final placeholders = List.filled(ids.length, '?').join(', ');
    await _database.customStatement(
      'DELETE FROM sync_queue WHERE id IN ($placeholders)',
      ids,
    );
  }

  Future<void> _marcarFallidas(List<int> ids, String error) async {
    if (ids.isEmpty) return;
    final placeholders = List.filled(ids.length, '?').join(', ');
    final msg = error.length > 400 ? error.substring(0, 400) : error;
    await _database.customStatement(
      'UPDATE sync_queue SET attempts = attempts + 1, last_error = ? '
      'WHERE id IN ($placeholders)',
      [msg, ...ids],
    );
  }

  Future<bool> _datosLocalesExistentes() async {
    final partes = SupabaseSyncDatasource.ordenPush
        .map((t) => '(SELECT COUNT(*) FROM "$t")')
        .join(' + ');
    final rows = await _database.customSelect('SELECT $partes AS total').get();
    final total = rows.isEmpty ? 0 : (rows.first.data['total'] as int? ?? 0);
    return total > 0;
  }

  // =========================================================================
  // Estado / preferencias
  // =========================================================================

  Future<void> _cargarUltimaSync(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keySync(userId));
    _ultimaSync = raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> _guardarUltimaSync(String userId, DateTime cuando) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySync(userId), cuando.toUtc().toIso8601String());
    _ultimaSync = cuando;
  }

  Future<void> _emitir({
    EstadoSyncEnum? estado,
    String? error,
    bool? vinculacion,
  }) async {
    final pendientes = await pendientesCount();
    _estado = EstadoSync(
      estado: estado ?? _inferirEstado(pendientes),
      pendientes: pendientes,
      ultimaSync: _ultimaSync,
      error: error,
      vinculacionPendiente: vinculacion ?? _estado.vinculacionPendiente,
    );
    if (!_estados.isClosed) _estados.add(_estado);
  }

  EstadoSyncEnum _inferirEstado(int pendientes) {
    if (!SupabaseConfig.isConfigured) return EstadoSyncEnum.noConfigurado;
    if (_auth.userIdActual == null) return EstadoSyncEnum.sinSesion;
    if (pendientes > 0) return EstadoSyncEnum.pendiente;
    return _ultimaSync != null
        ? EstadoSyncEnum.sincronizado
        : EstadoSyncEnum.idle;
  }

  String _resumenError(Object e) {
    final s = '$e';
    return s.length > 200 ? '${s.substring(0, 200)}…' : s;
  }

  static List<List<Map<String, Object?>>> _pedazos(
    List<Map<String, Object?>> filas,
    int tam,
  ) {
    final out = <List<Map<String, Object?>>>[];
    for (var i = 0; i < filas.length; i += tam) {
      out.add(
        filas.sublist(i, i + tam > filas.length ? filas.length : i + tam),
      );
    }
    return out;
  }

  /// Binding crudo para [GeneratedDatabase.customStatement]: el binder
  /// nativo solo garantiza int/double/String/null — DateTime se convierte
  /// a segundos unix (formato nativo de Drift para columnas dateTime) y
  /// bool a 0/1 (idem columnas boolean).
  static Object? _bind(Object? v) {
    if (v is DateTime) return v.millisecondsSinceEpoch ~/ 1000;
    if (v is bool) return v ? 1 : 0;
    return v;
  }
}
