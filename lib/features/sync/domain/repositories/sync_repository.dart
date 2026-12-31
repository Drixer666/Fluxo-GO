import 'package:fluxo_go/features/sync/domain/entities/estado_sync.dart';

/// Modo de vinculación inicial detectado al autenticarse.
enum ModoVinculacion {
  /// Nada que hacer (ya sincronizado o sin datos ni nube previa).
  noRequerida,

  /// Drift vacío → pull completo automático (la nube manda).
  pullAutomatico,

  /// Drift con datos locales y la nube sin histórico → el dueño debe
  /// confirmar: ¿subir lo local (push + pull) o solo descargar?
  confirmarSubida,
}

/// Contrato del motor de sincronización offline-first (Paso 28).
///
/// Drift/SQLite es la fuente principal; Supabase es la réplica del
/// dueño. La UI nunca llama a la red directamente: siempre vía este
/// repositorio (mutex `isSyncing` interno, cola persistente, reintentos).
abstract interface class SyncRepository {
  /// Stream del estado observable (UI: Ajustes + indicador del shell).
  Stream<EstadoSync> get estados;

  /// Cambios pendientes en la cola local.
  Future<int> pendientesCount();

  /// Último ciclo completo sin errores (por user_id).
  DateTime? get ultimaSync;

  /// Ciclo completo: push (orden de llaves foráneas) + pull incremental.
  /// Si ya hay un ciclo en marcha, devuelve el estado vigente (mutex).
  Future<EstadoSync> sincronizar();

  /// Diagnóstico de vinculación inicial tras iniciar sesión.
  Future<ModoVinculacion> modoVinculacion();

  /// Ejecuta la vinculación: [subirLocales] encola TODO lo local sin
  /// remoteId y hace push+pull; si es `false`, solo pull completo.
  Future<void> vincular({required bool subirLocales});

  /// Marca el estado "sin conexión" (lo usa el SyncService al detectar
  /// red caída; los pendientes permanecen en cola).
  Future<void> marcarSinConexion();

  /// Emite el estado con [EstadoSync.vinculacionPendiente] en true
  /// (hay datos locales que el dueño debe confirmar subir o no).
  Future<void> marcarVinculacionPendiente();

  /// Cierre de sesión: borra las 11 tablas de negocio, la cola y los
  /// `last_sync_at`. Conserva usuarios PIN locales, métodos de pago y
  /// backups (infraestructura del dispositivo).
  Future<void> limpiarTodoLocal();
}
