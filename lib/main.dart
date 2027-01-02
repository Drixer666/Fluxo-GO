import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fluxo_go/app/app.dart';
import 'package:fluxo_go/core/animation/motion_prefs.dart';
import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/core/net/supabase_http_client.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/antifraude/plataforma/pago_detector_servicio.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Preferencia de movimiento persistida (best-effort: nunca bloquea
  // el arranque; si falla, se conserva el movimiento activado).
  await MotionPrefs.load();
  await FluxoThemeMode.load();
  // Sincronización en la nube (Paso 28): SOLO si el build lleva
  // --dart-define SUPABASE_URL + SUPABASE_ANON_KEY. Sin defines, la app
  // corre 100% en modo local (builds de CI incluidas) y todo el flujo
  // de sync se omite sin tocar la red.
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.supabaseUrl,
      // anonKey está deprecado en supabase_flutter 2.18+; la clave
      // anon clásica funciona igual como publishableKey.
      publishableKey: SupabaseConfig.supabaseAnonKey,
      // Respaldo de DNS independiente (DoH) para teléfonos con DNS
      // roto/filtrado: OTP, sync, storage y functions dejan de morir
      // con "Sin conexión" (mismo patrón probado del cliente NIM).
      httpClient: supabaseHttpClientConDoh(),
    );
  }
  // Detector de notificaciones Yape/Plin → parser + voz + bandeja (§5).
  // No bloquea el arranque: si el canal nativo no existe (tests), el
  // servicio captura la excepción y queda inactivo.
  PagoDetectorServicio.instance.iniciar();

  // Contenedor de Riverpod como único sistema DI / estado de la app.
  runApp(const ProviderScope(child: FluxoGoApp()));
}
