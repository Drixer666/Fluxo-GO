import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/app/routes/app_routes.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/sync/data/sync_service.dart';
import 'package:fluxo_go/features/sync/presentation/providers/sync_providers.dart';

/// Raíz de la aplicación Fluxo GO.
/// Soporta tema dual **Mostrador Editorial** (Día / Noche) en vivo.
/// Además hospeda el ciclo de vida del [SyncService] (Paso 28): se
/// adjunta al primer frame y se desadjunta al.dispose, y mona los
/// efectos post-pull (invalidación de providers de lectura).
class FluxoGoApp extends ConsumerStatefulWidget {
  const FluxoGoApp({super.key});

  @override
  ConsumerState<FluxoGoApp> createState() => _FluxoGoAppState();
}

class _FluxoGoAppState extends ConsumerState<FluxoGoApp> {
  SyncService? _syncService;

  @override
  void initState() {
    super.initState();
    // Se resuelve tarde (post-frame) para no construir el grafo de
    // providers durante el primer frame; el servicio es no-op sin
    // Supabase configurado (builds de CI).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncService = ref.read(syncServiceProvider);
      _syncService!.attach();
    });
  }

  @override
  void dispose() {
    _syncService?.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Monta los efectos post-pull (invalidación de providers).
    ref.watch(syncEfectosProvider);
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
