import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/app/branch_ticker.dart';
import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/auth/presentation/providers/auth_providers.dart';
import 'package:fluxo_go/features/sync/domain/entities/estado_sync.dart';
import 'package:fluxo_go/features/sync/presentation/providers/sync_providers.dart';
import 'package:go_router/go_router.dart';

/// Contenedor con navegación inferior por tabs estilo Mostrador Editorial.
///
/// FIX PASO 27 — NO volver a `NavigationBar` (M3) en este archivo: en
/// Android 17 (Moto G53, targetSdk 36) la NavigationBar y su manejo de
/// insets producían franjas negras laterales (letterbox) en TODAS las
/// rutas del shell. Atribución por bisect (informes pasos 25-27):
///   - v0.1.0.78/TEST1 (con NavigationBar): franjas
///   - TEST4/v0.1.0.81 (sin PopScope, con NavigationBar): franjas
///   - TEST5/v0.1.0.82 (sin PopScope, sin NavigationBar): PERFECTO
/// La barra inferior ahora es un control propio ([_EditorialNavBar]) con
/// padding explícito por SafeArea — mismo diseño y tokens, sin la
/// maquinaria de insets del widget M3.
///
/// El PopScope del Paso 22 (back de Android 17 en rutas del shell:
/// atrás→POS, desde POS→diálogo de salida) se RESTAURA: TEST4 probó
/// que es inocente respecto a las franjas.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onTap(int index) {
    HapticFeedback.selectionClick();
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (navigationShell.currentIndex != 0) {
          navigationShell.goBranch(0);
          return;
        }
        final salir = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('¿Salir de Fluxo GO?'),
            content: const Text('Se cerrará la aplicación.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Salir'),
              ),
            ],
          ),
        );
        if (salir == true) {
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        body: Column(
          children: [
            Expanded(
              child: BranchTickerScope(
                currentIndex: navigationShell.currentIndex,
                child: navigationShell,
              ),
            ),
            _EditorialNavBar(
              currentIndex: navigationShell.currentIndex,
              isDark: isDark,
              onTap: _onTap,
            ),
          ],
        ),
      ),
    );
  }
}

/// Barra de navegación inferior propia — diseño Mostrador Editorial
/// (mismos tokens que la NavigationBar original: fondo grafito/tinta,
/// activo en cobre, labels 11px w800/w500).
class _EditorialNavBar extends StatelessWidget {
  const _EditorialNavBar({
    required this.currentIndex,
    required this.isDark,
    required this.onTap,
  });

  final int currentIndex;
  final bool isDark;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final navBg = isDark ? const Color(0xFF0F0D0B) : AppTheme.dayInk;
    final active = isDark ? AppTheme.accentCyan : AppTheme.dayCopper;
    return ColoredBox(
      color: navBg,
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _NavItem(
                icon: Icons.point_of_sale_outlined,
                selectedIcon: Icons.point_of_sale_rounded,
                label: 'POS',
                selected: currentIndex == 0,
                active: active,
                onTap: () => onTap(0),
              ),
            ),
            Expanded(
              child: _NavItem(
                icon: Icons.account_balance_wallet_outlined,
                selectedIcon: Icons.account_balance_wallet_rounded,
                label: 'Caja',
                selected: currentIndex == 1,
                active: active,
                onTap: () => onTap(1),
              ),
            ),
            Expanded(
              child: _NavItem(
                icon: Icons.inventory_2_outlined,
                selectedIcon: Icons.inventory_rounded,
                label: 'Inventario',
                selected: currentIndex == 2,
                active: active,
                onTap: () => onTap(2),
              ),
            ),
            Expanded(
              child: _NavItem(
                icon: Icons.people_outline,
                selectedIcon: Icons.people_rounded,
                label: 'Clientes',
                selected: currentIndex == 3,
                active: active,
                onTap: () => onTap(3),
              ),
            ),
            // Fase 5: acceso al Asistente IA (chat de solo lectura).
            Expanded(
              child: _NavItem(
                icon: Icons.smart_toy_outlined,
                selectedIcon: Icons.smart_toy_rounded,
                label: 'Asistente',
                selected: currentIndex == 4,
                active: active,
                onTap: () => onTap(4),
              ),
            ),
            Expanded(
              child: _NavItem(
                icon: Icons.settings_outlined,
                selectedIcon: Icons.settings_rounded,
                label: 'Ajustes',
                selected: currentIndex == 5,
                active: active,
                onTap: () => onTap(5),
              ),
            ),
            // Indicador discreto del estado de la nube (Paso 28).
            const _IndicadorNube(),
          ],
        ),
      ),
    );
  }
}

/// Indicador discreto de sincronización en la barra principal: icono de
/// nube coloreado según el estado; al tocarlo (con sesión) sincroniza
/// ahora. Desaparece por completo en builds sin Supabase configurado
/// (modo local puro — p. ej. los APK de CI).
class _IndicadorNube extends ConsumerWidget {
  const _IndicadorNube();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!SupabaseConfig.isConfigured) return const SizedBox.shrink();
    final estado =
        ref.watch(syncStateProvider).valueOrNull ?? const EstadoSync();
    final sesion = ref.watch(authStateProvider);
    final (icono, color, _) = _visual(estado);
    return SizedBox(
      width: 44,
      child: GestureDetector(
        // Con sesión: sincroniza ahora. Sin sesión (Fase 6.1): acceso
        // directo a la pantalla de correo OTP (/cuenta).
        onTap: sesion.autenticado
            ? () => ref.read(syncServiceProvider).sincronizarAhora()
            : () => context.go('/cuenta'),
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icono, size: 20, color: color),
            const SizedBox(height: 3),
            const Text(
              'Nube',
              style: TextStyle(
                color: Color(0xFFB8AEA2),
                fontSize: 9,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static (IconData, Color, String) _visual(EstadoSync e) {
    switch (e.estado) {
      case EstadoSyncEnum.noConfigurado:
        return (Icons.cloud_off_rounded, const Color(0xFFB8AEA2), 'No config.');
      case EstadoSyncEnum.sinSesion:
        return (Icons.cloud_off_rounded, const Color(0xFFB8AEA2), 'Local');
      case EstadoSyncEnum.idle:
        return (Icons.cloud_done_rounded, AppTheme.accentGreen, 'Al día');
      case EstadoSyncEnum.sincronizando:
        return (Icons.cloud_sync_rounded, AppTheme.accentCyan, 'Sincronizando');
      case EstadoSyncEnum.sincronizado:
        return (Icons.cloud_done_rounded, AppTheme.accentGreen, 'Sync');
      case EstadoSyncEnum.pendiente:
        return (
          Icons.cloud_upload_rounded,
          AppTheme.accentWarning,
          'Pendiente ${e.pendientes}',
        );
      case EstadoSyncEnum.sinConexion:
        return (Icons.wifi_off_rounded, const Color(0xFFB8AEA2), 'Sin red');
      case EstadoSyncEnum.error:
        return (Icons.error_outline_rounded, AppTheme.accentDanger, 'Error');
    }
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final Color active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? selectedIcon : icon,
              size: 24,
              color: selected ? active : const Color(0xFFB8AEA2),
            ),
            const SizedBox(height: 3),
            // FittedBox + ellipsis: con 6 pestañas (Fase 5) las etiquetas
            // largas ("Inventario", "Asistente") se encogen en vez de
            // desbordar en pantallas angostas.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected
                      ? const Color(0xFFFFFDF8)
                      : const Color(0xFFB8AEA2),
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
