import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // HapticFeedback (no lo re-exporta material)
import 'package:fluxo_go/app/branch_ticker.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:go_router/go_router.dart';

/// Contenedor con navegación inferior por tabs entre los módulos
/// operativos principales. Las rutas full-screen (`/productos`,
/// `/backup`) siguen accesibles desde Ajustes y por navegación directa.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _destinos = [
    NavigationDestination(
      icon: Icon(Icons.point_of_sale_rounded),
      selectedIcon: Icon(Icons.point_of_sale_rounded),
      label: 'POS',
    ),
    NavigationDestination(
      icon: Icon(Icons.account_balance_wallet_rounded),
      selectedIcon: Icon(Icons.account_balance_wallet_rounded),
      label: 'Caja',
    ),
    NavigationDestination(
      icon: Icon(Icons.inventory_rounded),
      selectedIcon: Icon(Icons.inventory_rounded),
      label: 'Inventario',
    ),
    NavigationDestination(
      icon: Icon(Icons.people_rounded),
      selectedIcon: Icon(Icons.people_rounded),
      label: 'Clientes',
    ),
    NavigationDestination(
      icon: Icon(Icons.settings_rounded),
      selectedIcon: Icon(Icons.settings_rounded),
      label: 'Ajustes',
    ),
  ];

  void _onTap(int index) {
    // Micro-feedback háptico al cambiar de tab (servicio estándar).
    HapticFeedback.selectionClick();
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Expone el tab activo a las branches: [BranchTickerHost] (en
      // cada ruta de rama) silencia el Ticker de las pestañas ocultas.
      body: BranchTickerScope(
        currentIndex: navigationShell.currentIndex,
        child: navigationShell,
      ),
      // Dock inferior con blur real PUNTUAL (Paso 15): única superficie
      // con BackdropFilter junto al panel de cobro — nunca en listas.
      // Clip exacto al tamaño del dock (recomendación oficial).
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppTheme.borderEmerald, width: 0.75),
          ),
        ),
        child: ClipRect(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: NavigationBar(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _onTap,
              backgroundColor: const Color(0xB3060A08),
              indicatorColor: AppTheme.accentGreen.withValues(alpha: 0.25),
              destinations: _destinos,
            ),
          ),
        ),
      ),
    );
  }
}
