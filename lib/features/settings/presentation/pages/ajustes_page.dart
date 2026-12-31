import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/constants/app_constants.dart';
import 'package:fluxo_go/core/animation/motion_prefs.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/users/presentation/providers/usuario_providers.dart';
import 'package:fluxo_go/features/users/presentation/widgets/pin_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:fluxo_go/core/animation/app_background.dart';

/// Pantalla de ajustes: sesión, información de la app y accesos rápidos.
class AjustesPage extends ConsumerWidget {
  const AjustesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesion = ref.watch(usuarioSesionProvider);
    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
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
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: sesion == null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.person_off_rounded,
                                      color: Colors.white70,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Sin sesión activa',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Identifícate para atribuir ventas, '
                                  'caja e inventario a un usuario real.',
                                  style: TextStyle(color: Colors.white70),
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  height: 44,
                                  child: GlassButton(
                                    onPressed: () => mostrarDialogoPin(
                                      context,
                                      ref,
                                      titulo: 'Iniciar sesión',
                                      motivo: 'Identifícate con tu usuario '
                                          'y PIN',
                                    ),
                                    color: AppTheme.accentGreen,
                                    child: const Text(
                                      'Iniciar sesión',
                                      style: TextStyle(
                                        color: Colors.black,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                const Icon(
                                  Icons.verified_user_rounded,
                                  color: AppTheme.accentGreen,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Sesión: ${sesion.usuario.username}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        'Rol: ${sesion.usuario.rol}',
                                        style: const TextStyle(
                                          color: AppTheme.accentCyan,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    ref.read(usuarioSesionProvider.notifier)
                                        .cerrarSesion();
                                  },
                                  child: const Text('Cerrar sesión'),
                                ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _ThemeModeCard(),
                  const SizedBox(height: 10),
                  const _ReduceMotionCard(),
                  const SizedBox(height: 10),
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
                    icon: Icons.receipt_long_rounded,
                    titulo: 'Historial de ventas',
                    subtitulo: 'Filtros por fecha, método y estado',
                    ruta: '/historial',
                  ),
                  _tile(
                    context,
                    icon: Icons.summarize_rounded,
                    titulo: 'Reportes del día',
                    subtitulo:
                        'Totales por método, top productos y caja',
                    ruta: '/reportes',
                  ),
                  _tile(
                    context,
                    icon: Icons.admin_panel_settings_rounded,
                    titulo: 'Usuarios y roles',
                    subtitulo: 'Admin y cajero con PIN',
                    ruta: '/usuarios',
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
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        child: ListTile(
          leading: Icon(icon, color: cs.primary),
          title: Text(
            titulo,
            style: TextStyle(
              color: cs.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            subtitulo,
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
          trailing: Icon(
            Icons.arrow_forward_ios_rounded,
            color: cs.secondary,
            size: 18,
          ),
          onTap: () => context.go(ruta),
        ),
      ),
    );
  }
}

/// Interruptor de tema Día (Papel & Tinta) / Noche (Grafito & Cobre).
class _ThemeModeCard extends StatelessWidget {
  const _ThemeModeCard();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: FluxoThemeMode.notifier,
      builder: (context, mode, _) {
        final isDark = mode == ThemeMode.dark;
        return GlassCard(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: SwitchListTile(
              value: isDark,
              activeThumbColor: cs.primary,
              secondary: Icon(
                isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                color: cs.secondary,
              ),
              title: Text(
                isDark ? 'Modo Noche (Grafito & Cobre)' : 'Modo Día (Papel & Tinta)',
                style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                isDark
                    ? 'Cálido y descansado para turnos nocturnos.'
                    : 'Máximo contraste bajo luz solar en mostrador.',
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
              ),
              onChanged: (v) => FluxoThemeMode.setDark(v),
            ),
          ),
        );
      },
    );
  }
}

/// Interruptor de "reducir movimiento" (persistido con
/// shared_preferences vía [MotionPrefs]). Se combina con la
/// preferencia del sistema (quitar animaciones): el movimiento se
/// reduce si cualquiera de las dos está activa.
class _ReduceMotionCard extends StatefulWidget {
  const _ReduceMotionCard();

  @override
  State<_ReduceMotionCard> createState() => _ReduceMotionCardState();
}

class _ReduceMotionCardState extends State<_ReduceMotionCard> {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<bool>(
      valueListenable: MotionPrefs.notifier,
      builder: (context, reduce, _) {
        return GlassCard(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: SwitchListTile(
              value: reduce,
              activeThumbColor: cs.primary,
              secondary: Icon(
                Icons.speed_rounded,
                color: cs.secondary,
              ),
              title: Text(
                'Reducir movimiento',
                style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                'Fondo estático y transiciones instantáneas. También '
                'respeta «quitar animaciones» del sistema.',
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
              ),
              onChanged: (v) => MotionPrefs.set(v),
            ),
          ),
        );
      },
    );
  }
}
