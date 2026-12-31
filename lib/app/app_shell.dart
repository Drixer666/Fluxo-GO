import 'package:material_ui/material_ui.dart';
import 'package:fluxo_go/app/branch_ticker.dart';
import 'package:go_router/go_router.dart';

/// TEST5 (diagóstico franjas negras Android 17): shell SIN NavigationBar
/// (única variable vs TEST4/v0.1.0.81, que ya tenía PopScope eliminado).
/// Sin barra inferior no hay switch de tabs — esperado en esta build de
/// prueba. Si las franjas desaparecen → la NavigationBar (o su manejo de
/// insets M3 en Android 17) es la causa.
///
/// La versión definitiva con tabs se restaura cuando el bisect cierre la
/// causa (ver informes Pasos 25/26 en Descargas).
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BranchTickerScope(
        currentIndex: navigationShell.currentIndex,
        child: navigationShell,
      ),
    );
  }
}
