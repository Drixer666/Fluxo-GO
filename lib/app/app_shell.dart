import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:fluxo_go/app/branch_ticker.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:go_router/go_router.dart';

/// Contenedor con navegación inferior por tabs estilo Mostrador Editorial.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _destinos = [
    NavigationDestination(
      icon: Icon(Icons.point_of_sale_outlined),
      selectedIcon: Icon(Icons.point_of_sale_rounded),
      label: 'POS',
    ),
    NavigationDestination(
      icon: Icon(Icons.account_balance_wallet_outlined),
      selectedIcon: Icon(Icons.account_balance_wallet_rounded),
      label: 'Caja',
    ),
    NavigationDestination(
      icon: Icon(Icons.inventory_2_outlined),
      selectedIcon: Icon(Icons.inventory_rounded),
      label: 'Inventario',
    ),
    NavigationDestination(
      icon: Icon(Icons.people_outline),
      selectedIcon: Icon(Icons.people_rounded),
      label: 'Clientes',
    ),
    NavigationDestination(
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings_rounded),
      label: 'Ajustes',
    ),
  ];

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
    final navBg = isDark ? const Color(0xFF0F0D0B) : AppTheme.dayInk;
    final activePill = isDark ? AppTheme.accentCyan : AppTheme.dayCopper;

    // TEST4 (diagóstico franjas negras Android 17): PopScope ELIMINADO —
    // única variable vs v0.1.0.78. El «atrás» vuelve al comportamiento
    // por defecto (puede salir de la app sin diálogo desde el POS:
    // esperado en esta build de prueba). Si las franjas desaparecen →
    // PopScope ↔ mecanismo de back de Android 17 es la causa.
    return Scaffold(
      body: BranchTickerScope(
        currentIndex: navigationShell.currentIndex,
        child: navigationShell,
      ),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: navBg,
          indicatorColor: activePill,
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              color: selected
                  ? const Color(0xFFFFFDF8)
                  : const Color(0xFFB8AEA2),
              fontSize: 11,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            );
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return IconThemeData(
              color: selected
                  ? const Color(0xFFFFFDF8)
                  : const Color(0xFFB8AEA2),
              size: 22,
            );
          }),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: _onTap,
          backgroundColor: navBg,
          indicatorColor: activePill,
          destinations: _destinos,
        ),
      ),
    );
  }
}
