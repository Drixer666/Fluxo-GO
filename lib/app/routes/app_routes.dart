import 'package:fluxo_go/app/app_shell.dart';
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
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/pos', builder: (context, state) => const PosPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/caja', builder: (context, state) => const CajaPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/inventario',
            builder: (context, state) => const InventarioPage(),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/clientes',
            builder: (context, state) => const ClientesPage(),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/ajustes',
            builder: (context, state) => const AjustesPage(),
          ),
        ]),
      ],
    ),
    GoRoute(
      path: '/',
      redirect: (context, state) => '/pos',
    ),
    GoRoute(
      path: '/productos',
      builder: (context, state) => const ProductosPage(),
    ),
    GoRoute(
      path: '/backup',
      builder: (context, state) => const BackupPage(),
    ),
    GoRoute(
      path: '/usuarios',
      builder: (context, state) => const UsuariosPage(),
    ),
    GoRoute(
      path: '/historial',
      builder: (context, state) => const HistorialVentasPage(),
    ),
    GoRoute(
      path: '/ventas/:folio',
      builder: (context, state) => DetalleVentaPage(
        folio: state.pathParameters['folio']!,
      ),
    ),
    GoRoute(
      path: '/reportes',
      builder: (context, state) => const ReportesPage(),
    ),
  ],
);
