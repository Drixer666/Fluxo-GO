import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/app/app.dart';
import 'package:fluxo_go/core/animation/motion_prefs.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Preferencia de movimiento persistida (best-effort: nunca bloquea
  // el arranque; si falla, se conserva el movimiento activado).
  await MotionPrefs.load();
  await FluxoThemeMode.load();
  // Contenedor de Riverpod como único sistema DI / estado de la app.
  runApp(
    const ProviderScope(
      child: FluxoGoApp(),
    ),
  );
}
