import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/app/app.dart';
import 'package:fluxo_go/core/animation/motion_prefs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Preferencia de movimiento persistida (best-effort: nunca bloquea
  // el arranque; si falla, se conserva el movimiento activado).
  await MotionPrefs.load();
  // Contenedor de Riverpod como único sistema DI / estado de la app.
  runApp(
    const ProviderScope(
      child: FluxoGoApp(),
    ),
  );
}
