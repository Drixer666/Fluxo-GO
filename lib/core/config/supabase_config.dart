/// Configuración de la sincronización en la nube (Paso 28).
///
/// Los valores llegan por `--dart-define` en tiempo de compilación:
/// ```
/// flutter build apk --release \
///   --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=eyJ... \
///   --dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com
/// ```
///
/// Sin defines, [isConfigured] es `false` y la app corre 100% en **modo
/// local** (todo el flujo de sync se omite; la UI lo indica con
/// discreción). Nunca hay valores por defecto hardcodeados.
class SupabaseConfig {
  SupabaseConfig._();

  /// URL del proyecto Supabase (ej. https://xxxx.supabase.co).
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Clave anon/publishable del proyecto Supabase.
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  /// OAuth client ID **web** de Google (audiencia del idToken que
  /// intercambiará Supabase). Requerido para el login con Google.
  static const String googleWebClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// La sincronización está disponible (URL + clave presentes).
  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Hay client ID de Google para pedir idTokens con audiencia web.
  static bool get hasGoogleClientId => googleWebClientId.isNotEmpty;
}
