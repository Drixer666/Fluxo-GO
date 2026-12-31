import 'package:material_ui/material_ui.dart';
import 'package:fluxo_go/app/routes/app_routes.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';

/// Raíz de la aplicación Fluxo GO.
/// Navegación mediante go_router; tema líquido/vidrio oscuro.
class FluxoGoApp extends StatelessWidget {
  const FluxoGoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Fluxo GO',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: appRouter,
    );
  }
}
