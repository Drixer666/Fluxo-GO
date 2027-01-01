import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';

/// Contrato de autenticación del dueño — **email OTP nativo de Supabase**
/// (código de 6 dígitos al correo; sin Google Cloud ni OAuth clients).
///
/// Implementación data: `AuthRepositoryImpl`. La app permanece utilizable
/// sin sesión: este repositorio solo gobierna la sincronización.
abstract interface class AuthRepository {
  /// Estado vigente al instante (sin awaits).
  EstadoSesion get estadoActual;

  /// Emite cada cambio de estado (sesión guardada, código enviado,
  /// autenticado, logout, error).
  Stream<EstadoSesion> get cambios;

  /// Envía el código de 6 dígitos al [email] (Supabase `signInWithOtp`).
  /// Al éxito emite `codigoEnviado`. Lanza [Exception] con mensaje
  /// amigable si falla (correo inválido, rate-limit, red…).
  Future<void> enviarCodigoLogin(String email);

  /// Verifica el [codigo] recibido en [email] (Supabase `verifyOTP`,
  /// `OtpType.email`). Al éxito la sesión queda viva y se emite
  /// `autenticado`. Si el código es incorrecto/expirado emite
  /// `codigoEnviado` con `error` (se puede reintentar sin reenviar).
  Future<EstadoSesion> verificarCodigoLogin(String email, String codigo);

  /// Vuelve desde `codigoEnviado` a `modoLocal` (botón "Cambiar correo").
  Future<void> cancelarEnvio();

  /// Cierra la sesión Supabase. La limpieza de la base local la orquesta
  /// el usecase [CerrarSesion] vía SyncRepository.
  Future<void> cerrarSesion();

  /// `user_id` actual (null sin sesión) — lo usan el sync y el push.
  String? get userIdActual;
}
