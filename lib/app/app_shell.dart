import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:fluxo_go/app/branch_ticker.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:go_router/go_router.dart';

/// Contenedor con navegación inferior por tabs (rediseño 2027 §1).
///
/// FIX PASO 27 — NO volver a `NavigationBar` (M3) en este archivo: en
/// Android 17 (Moto G53, targetSdk 36) la NavigationBar y su manejo de
/// insets producían franjas negras laterales (letterbox) en TODAS las
/// rutas del shell. La barra es un control propio ([_EditorialNavBar])
/// con padding explícito por SafeArea.
///
/// Rediseño 2027: exactamente 5 ítems distribuidos con
/// [MainAxisAlignment.spaceAround], SIN el badge de Nube apretado en el
/// borde derecho (ese estado vive ahora en la pill `NubePill` del
/// header de cada pantalla). El Asistente IA se alcanza en 1 toque
/// desde el header del POS y desde Ajustes (ruta full-screen `/asistente`).
///
/// El PopScope del Paso 22 (back de Android 17 en rutas del shell:
/// atrás→POS, desde POS→diálogo de salida) se MANTIENE: probado inocente
/// respecto a las franjas.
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

/// Barra de navegación inferior propia — rediseño 2027: altura 64 px
/// (+ SafeArea inferior), fondo `surfaceNav`, borde superior 1 px
/// `borderSubtle`, 5 ítems con `spaceAround`. Activo: ícono 22 px y
/// texto 11 px w600 en coral; inactivo: `textMuted`.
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
    final navBg = isDark ? AppTheme.surfaceNav : AppTheme.dayInk;
    final borde = isDark ? AppTheme.borderSubtle : AppTheme.dayInk;
    final activo = isDark ? AppTheme.coral : AppTheme.dayCopper;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: navBg,
        border: Border(top: BorderSide(color: borde, width: 1.0)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              // Flexible + FittedBox (dentro de _NavItem): los ítems se
              // distribuyen uniformes y "Inventario" se encoge en
              // pantallas angostas en vez de desbordar (smoke test
              // 360x640).
              Flexible(
                child: _NavItem(
                  icon: Icons.point_of_sale_outlined,
                  selectedIcon: Icons.point_of_sale_rounded,
                  label: 'POS',
                  selected: currentIndex == 0,
                  active: activo,
                  isDark: isDark,
                  onTap: () => onTap(0),
                ),
              ),
              Flexible(
                child: _NavItem(
                  icon: Icons.account_balance_wallet_outlined,
                  selectedIcon: Icons.account_balance_wallet_rounded,
                  label: 'Caja',
                  selected: currentIndex == 1,
                  active: activo,
                  isDark: isDark,
                  onTap: () => onTap(1),
                ),
              ),
              Flexible(
                child: _NavItem(
                  icon: Icons.inventory_2_outlined,
                  selectedIcon: Icons.inventory_rounded,
                  label: 'Inventario',
                  selected: currentIndex == 2,
                  active: activo,
                  isDark: isDark,
                  onTap: () => onTap(2),
                ),
              ),
              Flexible(
                child: _NavItem(
                  icon: Icons.people_outline,
                  selectedIcon: Icons.people_rounded,
                  label: 'Clientes',
                  selected: currentIndex == 3,
                  active: activo,
                  isDark: isDark,
                  onTap: () => onTap(3),
                ),
              ),
              Flexible(
                child: _NavItem(
                  icon: Icons.settings_outlined,
                  selectedIcon: Icons.settings_rounded,
                  label: 'Ajustes',
                  selected: currentIndex == 4,
                  active: activo,
                  isDark: isDark,
                  onTap: () => onTap(4),
                ),
              ),
            ],
          ),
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
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final Color active;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final inactivo = isDark ? AppTheme.textMuted : AppTheme.dayInkSecondary;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? selectedIcon : icon,
              size: 22,
              color: selected ? active : inactivo,
            ),
            const SizedBox(height: 3),
            // FittedBox + ellipsis: etiquetas largas ("Inventario") se
            // encogen en vez de desbordar en pantallas angostas.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  // Spec §1: ítem activo = ícono Y texto en coral.
                  color: selected ? active : inactivo,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
