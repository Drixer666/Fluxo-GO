import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/core/constants/app_constants.dart';
import 'package:fluxo_go/core/animation/motion_prefs.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/domain/usecases/cerrar_sesion.dart';
import 'package:fluxo_go/features/auth/presentation/providers/auth_providers.dart';
import 'package:fluxo_go/features/sync/domain/entities/estado_sync.dart';
import 'package:fluxo_go/features/sync/presentation/providers/sync_providers.dart';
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
                  const _SyncCard(),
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

/// Tarjeta de sincronización con la nube (Paso 28, solo dueño).
///
/// Sin `--dart-define` de Supabase muestra el estado "no configurada"
/// (la app sigue 100% local). Con configuración: login con Google,
/// estado del sync, última sincronización, sincronizar ahora, vinculación
/// de datos locales y cierre de sesión (avisando si hay pendientes).
class _SyncCard extends ConsumerWidget {
  const _SyncCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!SupabaseConfig.isConfigured) {
      return GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.cloud_off_rounded, color: Colors.white38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sincronización en la nube',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'No configurada en esta build. Se activa al compilar '
                      'con --dart-define=SUPABASE_URL=… '
                      'SUPABASE_ANON_KEY=… GOOGLE_WEB_CLIENT_ID=…',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final sesion = ref.watch(authStateProvider);
    final syncEstado =
        ref.watch(syncStateProvider).valueOrNull ?? const EstadoSync();
    final (icono, color, texto) = _visualEstado(syncEstado);

    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icono, color: color, size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Sincronización en la nube',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  texto,
                  style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            if (syncEstado.ultimaSync != null) ...[
              const SizedBox(height: 6),
              Text(
                'Última sincronización: '
                '${DateFormat('dd/MM/yyyy HH:mm').format(syncEstado.ultimaSync!.toLocal())}',
                style: const TextStyle(color: Colors.white54, fontSize: 11),
              ),
            ],
            if (syncEstado.error != null &&
                syncEstado.estado == EstadoSyncEnum.error) ...[
              const SizedBox(height: 6),
              Text(
                syncEstado.error!,
                style: const TextStyle(
                  color: AppTheme.accentDanger,
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
            ],
            if (syncEstado.vinculacionPendiente) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 42,
                child: FilledButton.tonalIcon(
                  onPressed: () => _vincularFlow(context, ref),
                  icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                  label: const Text('Vincular datos locales'),
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (!sesion.autenticado)
              SizedBox(
                width: double.infinity,
                height: 44,
                child: sesion.estado == EstadoSesionEnum.cargando
                    ? const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        ),
                      )
                    : GlassButton(
                        onPressed: () => ref
                            .read(authStateProvider.notifier)
                            .loginGoogle(),
                        color: AppTheme.accentGreen,
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.g_mobiledata_rounded, size: 28),
                            SizedBox(width: 6),
                            Text(
                              'Iniciar sesión con Google',
                              style: TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
              )
            else ...[
              Row(
                children: [
                  const Icon(
                    Icons.account_circle_rounded,
                    color: AppTheme.accentGreen,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      sesion.email ?? 'Cuenta vinculada',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: FilledButton.tonalIcon(
                        onPressed: syncEstado.estado == EstadoSyncEnum
                                .sincronizando
                            ? null
                            : () => ref
                                .read(syncServiceProvider)
                                .sincronizarAhora(),
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: const Text('Sincronizar ahora'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: OutlinedButton.icon(
                        onPressed: () => _cerrarSesionFlow(context, ref),
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text('Cerrar sesión'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Visual (icono, color, texto) del estado de sync — espejo del
  /// indicador del shell (app_shell.dart).
  static (IconData, Color, String) _visualEstado(EstadoSync e) {
    switch (e.estado) {
      case EstadoSyncEnum.noConfigurado:
        return (Icons.cloud_off_rounded, Colors.white38, 'No configurada');
      case EstadoSyncEnum.sinSesion:
        return (Icons.cloud_off_rounded, Colors.white38, 'Modo local');
      case EstadoSyncEnum.idle:
        return (Icons.cloud_done_rounded, AppTheme.accentGreen, 'Al día');
      case EstadoSyncEnum.sincronizando:
        return (
          Icons.cloud_sync_rounded,
          AppTheme.accentCyan,
          'Sincronizando…',
        );
      case EstadoSyncEnum.sincronizado:
        return (Icons.cloud_done_rounded, AppTheme.accentGreen, 'Sincronizado');
      case EstadoSyncEnum.pendiente:
        return (
          Icons.cloud_upload_rounded,
          AppTheme.accentWarning,
          'Pendiente: ${e.pendientes}',
        );
      case EstadoSyncEnum.sinConexion:
        return (Icons.wifi_off_rounded, Colors.white54, 'Sin conexión');
      case EstadoSyncEnum.error:
        return (Icons.error_outline_rounded, AppTheme.accentDanger, 'Error');
    }
  }

  /// Cierre de sesión con aviso de cambios pendientes (ofrece
  /// sincronizar primero) y limpieza local vía usecase CerrarSesion.
  Future<void> _cerrarSesionFlow(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(syncRepositoryProvider);
    final pendientes = await repo.pendientesCount();
    if (!context.mounted) return;
    if (pendientes > 0) {
      final accion = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cambios pendientes'),
          content: Text(
            'Hay $pendientes cambio(s) sin subir a la nube. '
            '¿Sincronizar antes de cerrar sesión?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancelar'),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'salir'),
              child: const Text('Salir igual'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'sincronizar'),
              child: const Text('Sincronizar y salir'),
            ),
          ],
        ),
      );
      if (accion == null || accion == 'cancelar') return;
      if (accion == 'sincronizar') {
        await ref.read(syncServiceProvider).sincronizarAhora();
      }
    }
    if (!context.mounted) return;
    await CerrarSesion(ref.read(authRepositoryProvider), repo)();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sesión cerrada. Datos de negocio locales borrados.'),
      ),
    );
  }

  /// Vinculación inicial: ¿subir lo local, solo bajar, o después?
  Future<void> _vincularFlow(BuildContext context, WidgetRef ref) async {
    final accion = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vincular datos locales'),
        content: const Text(
          'Este dispositivo tiene datos de negocio que la nube aún no '
          'conoce. ¿Subirlos (y luego descargar lo remoto) o solo '
          'descargar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'luego'),
            child: const Text('Ahora no'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'bajar'),
            child: const Text('Solo descargar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'subir'),
            child: const Text('Subir y sincronizar'),
          ),
        ],
      ),
    );
    if (accion == null || accion == 'luego') return;
    await ref
        .read(syncServiceProvider)
        .vincularManual(subirLocales: accion == 'subir');
  }
}
