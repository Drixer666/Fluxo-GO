import 'package:material_ui/material_ui.dart';
import 'package:fluxo_go/app/routes/app_routes.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';

/// Raíz de la aplicación Fluxo GO.
/// Soporta tema dual **Mostrador Editorial** (Día / Noche) en vivo.
class FluxoGoApp extends StatelessWidget {
  const FluxoGoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: FluxoThemeMode.notifier,
      builder: (context, mode, _) => MaterialApp.router(
        title: 'Fluxo GO',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        routerConfig: appRouter,
      ),
    );
  }
}
