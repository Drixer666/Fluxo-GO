import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';

/// Contrato de autenticación del dueño (Google → Supabase).
///
/// Implementación data: `AuthRepositoryImpl` (google_sign_in +
/// supabase.auth.signInWithIdToken). La app permanece utilizable sin
/// sesión: este repositorio solo gobierna la sincronización.
abstract interface class AuthRepository {
  /// Estado vigente al instante (sin awaits).
  EstadoSesion get estadoActual;

  /// Emite cada cambio de estado (sesión guardada, login, logout, error).
  Stream<EstadoSesion> get cambios;

  /// Login interactivo con Google e intercambio del idToken por una
  /// sesión Supabase. Lanza [Exception] si el usuario cancela o falla.
  Future<EstadoSesion> iniciarSesionGoogle();

  /// Cierra la sesión (Google + Supabase). La limpieza de la base local
  /// la orquesta el usecase [CerrarSesion] vía SyncRepository.
  Future<void> cerrarSesion();

  /// `user_id` actual (null sin sesión) — lo usan el sync y el push.
  String? get userIdActual;
}
