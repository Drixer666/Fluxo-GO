import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:fluxo_go/app/branch_ticker.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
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
            Expanded(
              child: _NavItem(
                icon: Icons.settings_outlined,
                selectedIcon: Icons.settings_rounded,
                label: 'Ajustes',
                selected: currentIndex == 4,
                active: active,
                onTap: () => onTap(4),
              ),
            ),
          ],
        ),
      ),
    );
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
            Text(
              label,
              style: TextStyle(
                color: selected
                    ? const Color(0xFFFFFDF8)
                    : const Color(0xFFB8AEA2),
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
