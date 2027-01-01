import 'package:fluxo_go/app/app_shell.dart';
import 'package:fluxo_go/app/branch_ticker.dart';
import 'package:fluxo_go/core/animation/app_transitions.dart';
import 'package:fluxo_go/features/ai_assistant/presentation/pages/asistente_page.dart';
import 'package:fluxo_go/features/auth/presentation/pages/cuenta_page.dart';
import 'package:fluxo_go/features/backup/presentation/pages/backup_page.dart';
import 'package:fluxo_go/features/cash_drawer/presentation/pages/caja_page.dart';
import 'package:fluxo_go/features/customers/presentation/pages/clientes_page.dart';
import 'package:fluxo_go/features/inventory/presentation/pages/inventario_page.dart';
import 'package:fluxo_go/features/products/presentation/pages/productos_page.dart';
import 'package:fluxo_go/features/reports/presentation/pages/reportes_page.dart';
import 'package:fluxo_go/features/sales/presentation/pages/detalle_venta_page.dart';
import 'package:fluxo_go/features/sales/presentation/pages/historial_ventas_page.dart';
import 'package:fluxo_go/features/sales/presentation/pages/pos_page.dart';
import 'package:fluxo_go/features/settings/presentation/pages/ajustes_page.dart';
import 'package:fluxo_go/features/users/presentation/pages/usuarios_page.dart';
import 'package:go_router/go_router.dart';

/// Rutas operativas (tabs en `/pos`, `/caja`, `/inventario`, `/clientes`,
/// `/ajustes`) y rutas full-screen (`/productos`, `/backup`).
final GoRouter appRouter = GoRouter(
  initialLocation: '/pos',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          AppShell(navigationShell: navigationShell),
      // Cada rama va envuelta en [BranchTickerHost] con su índice
      // estático: el Ticker de las pestañas ocultas se silencia.
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/pos',
              builder: (context, state) =>
                  const BranchTickerHost(index: 0, child: PosPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/caja',
              builder: (context, state) =>
                  const BranchTickerHost(index: 1, child: CajaPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/inventario',
              builder: (context, state) =>
                  const BranchTickerHost(index: 2, child: InventarioPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/clientes',
              builder: (context, state) =>
                  const BranchTickerHost(index: 3, child: ClientesPage()),
            ),
          ],
        ),
        // Rediseño 2027: la barra inferior vuelve a 5 ítems limpios; el
        // Asistente IA es ruta full-screen (acceso en 1 toque desde el
        // header del POS y desde la fila "Asistente IA" de Ajustes).
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/ajustes',
              builder: (context, state) =>
                  const BranchTickerHost(index: 4, child: AjustesPage()),
            ),
          ],
        ),
      ],
    ),
    GoRoute(path: '/', redirect: (context, state) => '/pos'),
    // Rutas full-screen con transición fluida (fade + slide sutil,
    // 220/200 ms) vía customSlidePage; instantáneas si el movimiento
    // está reducido (sistema o interruptor in-app).
    GoRoute(
      path: '/productos',
      pageBuilder: (context, state) => customSlidePage(
        context: context,
        state: state,
        child: const ProductosPage(),
      ),
    ),
    GoRoute(
      path: '/backup',
      pageBuilder: (context, state) => customSlidePage(
        context: context,
        state: state,
        child: const BackupPage(),
      ),
    ),
    GoRoute(
      path: '/usuarios',
      pageBuilder: (context, state) => customSlidePage(
        context: context,
        state: state,
        child: const UsuariosPage(),
      ),
    ),
    // Fase 6.1: cuenta/vinculación por correo OTP (pantalla dedicada).
    GoRoute(
      path: '/cuenta',
      pageBuilder: (context, state) => customSlidePage(
        context: context,
        state: state,
        child: const CuentaPage(),
      ),
    ),
    // Fase 5 + rediseño 2027: Asistente IA (full-screen; el chat vive
    // en Drift, así que abrir/cerrar la ruta no pierde historial).
    GoRoute(
      path: '/asistente',
      pageBuilder: (context, state) => customSlidePage(
        context: context,
        state: state,
        child: const AsistentePage(),
      ),
    ),
    GoRoute(
      path: '/historial',
      pageBuilder: (context, state) => customSlidePage(
        context: context,
        state: state,
        child: const HistorialVentasPage(),
      ),
    ),
    GoRoute(
      path: '/ventas/:folio',
      pageBuilder: (context, state) => customSlidePage(
        context: context,
        state: state,
        child: DetalleVentaPage(folio: state.pathParameters['folio']!),
      ),
    ),
    GoRoute(
      path: '/reportes',
      pageBuilder: (context, state) => customSlidePage(
        context: context,
        state: state,
        child: const ReportesPage(),
      ),
    ),
  ],
);
