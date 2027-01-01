/// Configuración de la sincronización en la nube (Paso 28).
///
/// Los valores llegan por `--dart-define` en tiempo de compilación:
/// ```
/// flutter build apk --release \
///   --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=eyJ... \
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
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  /// La sincronización está disponible (URL + clave presentes).
  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
