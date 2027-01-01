/// Estado de la sesión de sincronización (solo dueño).
///
/// La app es offline-first: [modoLocal] y [noConfigurado] son estados
/// plenamente operativos — todo el POS funciona sin cuenta. La sesión de
/// Supabase (email OTP) solo habilita la sincronización con la nube.
enum EstadoSesionEnum {
  /// Sin `--dart-define` de Supabase: la nube no existe en esta build.
  noConfigurado,

  /// Build con Supabase configurado, sin cuenta iniciada (uso normal
  /// offline).
  modoLocal,

  /// Consultando la sesión guardada / enviando o verificando el código.
  cargando,

  /// Código de 6 dígitos enviado al email; esperando que el dueño lo
  /// teclee para verificar (login por email OTP de Supabase).
  codigoEnviado,

  /// Dueño autenticado (sesión Supabase viva).
  autenticado,

  /// Error de red/configuración/correo (reintenta disponible).
  error,
}

class EstadoSesion {
  const EstadoSesion({
    required this.estado,
    this.email,
    this.userId,
    this.error,
  });

  final EstadoSesionEnum estado;

  /// Email de la cuenta vinculada (cuando [autenticado]).
  final String? email;

  /// `auth.users.id` de Supabase (user_id de todas las filas sync).
  final String? userId;

  final String? error;

  bool get autenticado => estado == EstadoSesionEnum.autenticado;

  bool get configurado => estado != EstadoSesionEnum.noConfigurado;

  EstadoSesion copyWith({
    EstadoSesionEnum? estado,
    String? email,
    String? userId,
    String? error,
  }) {
    return EstadoSesion(
      estado: estado ?? this.estado,
      email: email ?? this.email,
      userId: userId ?? this.userId,
      error: error ?? this.error,
    );
  }
}
