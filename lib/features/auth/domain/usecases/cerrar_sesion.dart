import 'package:fluxo_go/features/sync/domain/repositories/sync_repository.dart';
import 'package:fluxo_go/features/auth/domain/repositories/auth_repository.dart';

/// Caso de uso: cerrar sesión del dueño.
///
/// La UI (Ajustes) gestiona el diálogo previo: si hay cambios pendientes
/// en la cola de sync, avisa y ofrece sincronizar antes; al confirmar,
/// este usecase cierra la sesión (Google + Supabase) y limpia la base
/// local de datos de negocio + cola + `last_sync_at` (los usuarios PIN
/// locales, los métodos de pago y el registro de backups se conservan:
/// son infraestructura del dispositivo, el bootstrap del primer usuario
/// vuelve a crearse solo si faltara).
class CerrarSesion {
  const CerrarSesion(this._auth, this._sync);

  final AuthRepository _auth;
  final SyncRepository _sync;

  Future<void> call() async {
    await _auth.cerrarSesion();
    await _sync.limpiarTodoLocal();
  }
}
