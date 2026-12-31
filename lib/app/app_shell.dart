import 'package:material_ui/material_ui.dart';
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

  // Iconos Material abiertos: outlined en reposo, filled al activar
  // (guía M3 de navigation bar). Paso 16.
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
    // Micro-feedback háptico al cambiar de tab (servicio estándar).
    HapticFeedback.selectionClick();
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    // PopScope en la raíz (Paso 22): con el predictive back de
    // Android 17 en shell routes la ventana entra en bucle de
    // encogimiento. canPop=false siempre: atrás vuelve al POS y
    // desde el POS pide confirmación de salida.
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
      // Expone el tab activo a las branches: [BranchTickerHost] (en
      // cada ruta de rama) silencia el Ticker de las pestañas ocultas.
      body: BranchTickerScope(
        currentIndex: navigationShell.currentIndex,
        child: navigationShell,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _onTap,
        // Superficie tonal M3 (Paso 16): sin blur, contraste directo.
        backgroundColor: AppTheme.surfaceContainer,
        indicatorColor: AppTheme.accentGreen.withValues(alpha: 0.3),
        destinations: _destinos,
      ),
      ),
    );
  }
}
