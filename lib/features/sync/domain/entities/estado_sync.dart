/// Estado observable del ciclo de sincronización (lo consume la UI de
/// Ajustes y el indicador de nube del shell).
enum EstadoSyncEnum {
  /// Build sin `--dart-define` de Supabase: la nube no existe.
  noConfigurado,

  /// Configurado pero sin sesión del dueño iniciada (modo local).
  sinSesion,

  /// En espera: sin cambios pendientes ni acción en curso.
  idle,

  /// Ciclo push+pull en marcha.
  sincronizando,

  /// Último ciclo completo sin errores.
  sincronizado,

  /// Hay cambios locales pendientes de subir (cola > 0).
  pendiente,

  /// Sin conectividad: el ciclo se reencolará al recuperar red.
  sinConexion,

  /// Último ciclo terminó con error (ver [error]); los pendientes se
  /// mantienen en cola para reintentar.
  error,
}

class EstadoSync {
  const EstadoSync({
    this.estado = EstadoSyncEnum.idle,
    this.pendientes = 0,
    this.ultimaSync,
    this.error,
    this.vinculacionPendiente = false,
  });

  final EstadoSyncEnum estado;

  /// Cambios locales en la cola de sync (Pendiente: N cambios).
  final int pendientes;

  /// Fecha/hora del último ciclo completo sin errores (por user_id en
  /// shared_preferences).
  final DateTime? ultimaSync;

  final String? error;

  /// Hay datos locales previos que el dueño debe confirmar subir (o no)
  /// en la vinculación inicial con la nube.
  final bool vinculacionPendiente;
}
