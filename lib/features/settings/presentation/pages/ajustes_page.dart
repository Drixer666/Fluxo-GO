import 'package:flutter/material.dart';
import 'package:fluxo_go/core/constants/app_constants.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:go_router/go_router.dart';

/// Pantalla de ajustes: información de la app y accesos rápidos.
class AjustesPage extends StatelessWidget {
  const AjustesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF06110C),
                  Color(0xFF0A0A0C),
                  Color(0xFF06161A),
                ],
              ),
            ),
            child: SizedBox.expand(),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const GlassCard(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Icon(
                            Icons.settings_rounded,
                            color: AppTheme.accentGreen,
                            size: 36,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Ajustes',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '${AppConstants.appName} · v${AppConstants.version} · '
                                  '${AppConstants.packageName}',
                                  style: TextStyle(
                                    color: AppTheme.accentCyan,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _tile(
                    context,
                    icon: Icons.point_of_sale_rounded,
                    titulo: 'Punto de venta',
                    subtitulo: 'Cobrar, buscar productos y escanear',
                    ruta: '/pos',
                  ),
                  _tile(
                    context,
                    icon: Icons.account_balance_wallet_rounded,
                    titulo: 'Caja',
                    subtitulo: 'Apertura, cierre y corte',
                    ruta: '/caja',
                  ),
                  _tile(
                    context,
                    icon: Icons.inventory_rounded,
                    titulo: 'Inventario',
                    subtitulo: 'Entradas, salidas, ajustes y devoluciones',
                    ruta: '/inventario',
                  ),
                  _tile(
                    context,
                    icon: Icons.people_rounded,
                    titulo: 'Clientes y fiados',
                    subtitulo: 'Deuda, créditos y abonos',
                    ruta: '/clientes',
                  ),
                  _tile(
                    context,
                    icon: Icons.backup_rounded,
                    titulo: 'Backup y restauración',
                    subtitulo: 'ZIP con SHA-256 de la base completa',
                    ruta: '/backup',
                  ),
                  const SizedBox(height: 16),
                  const GlassCard(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Lector de código de barras',
                            style: TextStyle(
                              color: AppTheme.accentCyan,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Lector HID (USB/Bluetooth/Wi-Fi): actúa como '
                            'teclado. Enfoca la búsqueda del POS, escanea y '
                            'presiona Enter: si el código existe, se agrega '
                            'al carrito al instante. La cámara (ícono en el '
                            'buscador) es el respaldo con barcode_scan2.',
                            style: TextStyle(color: Colors.white70, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String titulo,
    required String subtitulo,
    required String ruta,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        child: ListTile(
          leading: Icon(icon, color: AppTheme.accentGreen),
          title: Text(
            titulo,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            subtitulo,
            style: const TextStyle(color: Colors.white70),
          ),
          trailing: const Icon(
            Icons.arrow_forward_ios_rounded,
            color: AppTheme.accentCyan,
            size: 18,
          ),
          onTap: () => context.go(ruta),
        ),
      ),
    );
  }
}
