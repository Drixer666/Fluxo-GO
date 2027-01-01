import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/presentation/providers/auth_providers.dart';
import 'package:fluxo_go/features/sync/domain/entities/estado_sync.dart';
import 'package:fluxo_go/features/sync/presentation/providers/sync_providers.dart';

/// Pill `Nube` del header (rediseño 2027 §1): estado de la
/// sincronización del dueño en un solo punto de toque.
///
/// - Sincronizado: fondo `mintBgSoft`, borde menta 55%, texto
///   "Nube ✓" en menta 12 px w600.
/// - Subiendo / pendiente: coral ("Subiendo"). Sin conexión: gris
///   ("Offline"). Error: rojo suave ("Error"). Sin sesión: coral
///   ("Vincular").
/// - Alto 30 px, radio pill 999; al tocar navega a `/cuenta`
///   (pantalla dedicada de Email OTP / estado de sincronización).
/// - Desaparece en builds sin `--dart-define` de Supabase (modo local
///   puro): no hay nube que mostrar.
class NubePill extends ConsumerWidget {
  const NubePill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!SupabaseConfig.isConfigured) return const SizedBox.shrink();
    final sesion = ref.watch(authStateProvider);
    final estado =
        ref.watch(syncStateProvider).valueOrNull ?? const EstadoSync();
    final (texto, color, borde, fondo) = _visual(sesion, estado);
    return GestureDetector(
      onTap: () => context.go('/cuenta'),
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: borde),
        ),
        child: Center(
          child: Text(
            texto,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ),
    );
  }

  static (String, Color, Color, Color) _visual(
    EstadoSesion sesion,
    EstadoSync estado,
  ) {
    // sin sesión → vincular (coral).
    if (!sesion.autenticado) {
      return (
        'Vincular',
        AppTheme.coral,
        AppTheme.coralBorderSoft,
        AppTheme.coralBgSoft,
      );
    }
    switch (estado.estado) {
      case EstadoSyncEnum.sincronizado:
      case EstadoSyncEnum.idle:
        return (
          'Nube ✓',
          AppTheme.mint,
          const Color(0x8C3ED598), // menta 55%
          AppTheme.mintBgSoft,
        );
      case EstadoSyncEnum.sincronizando:
      case EstadoSyncEnum.pendiente:
        return (
          'Subiendo',
          AppTheme.coral,
          AppTheme.coralBorderSoft,
          AppTheme.coralBgSoft,
        );
      case EstadoSyncEnum.sinConexion:
        return (
          'Offline',
          AppTheme.textMuted,
          AppTheme.borderSubtle,
          AppTheme.surfaceInput,
        );
      case EstadoSyncEnum.error:
        return (
          'Error',
          AppTheme.dangerText,
          AppTheme.borderDanger,
          AppTheme.dangerBgSoft,
        );
      case EstadoSyncEnum.noConfigurado:
      case EstadoSyncEnum.sinSesion:
        return (
          'Nube',
          AppTheme.textMuted,
          AppTheme.borderSubtle,
          AppTheme.surfaceInput,
        );
    }
  }
}
