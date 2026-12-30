import 'package:flutter/material.dart';
import 'package:fluxo_go/features/cash_drawer/presentation/pages/caja_page.dart';
import 'package:fluxo_go/features/customers/presentation/pages/clientes_page.dart';
import 'package:fluxo_go/features/backup/presentation/pages/backup_page.dart';
import 'package:fluxo_go/features/inventory/presentation/pages/inventario_page.dart';
import 'package:fluxo_go/features/settings/presentation/pages/ajustes_page.dart';
import 'package:fluxo_go/features/sales/presentation/pages/pos_page.dart';
import 'package:go_router/go_router.dart';

/// Definición de rutas con nombre y guards básicos (caja abierta, etc.).
final GoRouter appRouter = GoRouter(
  initialLocation: '/pos',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const Scaffold(
        body: Center(child: Text('Fluxo GO — Pantalla de inicio')),
      ),
    ),
    GoRoute(
      path: '/pos',
      builder: (context, state) => const PosPage(),
    ),
    GoRoute(
      path: '/caja',
      builder: (context, state) => const CajaPage(),
    ),
    GoRoute(
      path: '/productos',
      builder: (context, state) => const Scaffold(
        body: Center(child: Text('Catálogo de productos')),
      ),
    ),
    GoRoute(
      path: '/clientes',
      builder: (context, state) => const ClientesPage(),
    ),
    GoRoute(
      path: '/inventario',
      builder: (context, state) => const InventarioPage(),
    ),
    GoRoute(
      path: '/backup',
      builder: (context, state) => const BackupPage(),
    ),
    GoRoute(
      path: '/ajustes',
      builder: (context, state) => const AjustesPage(),
    ),
  ],
);
