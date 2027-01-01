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
import 'package:fluxo_go/features/settings/presentation/providers/negocio_providers.dart';
import 'package:fluxo_go/features/settings/presentation/widgets/negocio_config_form.dart';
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
                  const _NegocioCard(),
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

/// Tarjeta de datos del negocio (Fase 1): nombre, moneda, teléfono y
/// logo. Es la misma configuración que pide el onboarding la primera
/// vez; aquí se edita después. Persiste en Drift y sincroniza.
class _NegocioCard extends ConsumerWidget {
  const _NegocioCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final negocio = ref.watch(negocioConfigProvider);
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.store_rounded, color: cs.primary, size: 22),
                const SizedBox(width: 8),
                Text(
                  'Datos del negocio',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            negocio.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              ),
              error: (e, _) => Text(
                'No se pudo cargar la configuración del negocio.',
                style: TextStyle(color: cs.error, fontSize: 12),
              ),
              data: (cfg) => NegocioConfigForm(
                key: ValueKey(
                  '${cfg.nombre}|${cfg.simboloMoneda}|${cfg.codigoMoneda}|'
                  '${cfg.telefono}|${cfg.logoRuta}',
                ),
                initial: cfg,
                onGuardar: (config) async {
                  await ref
                      .read(negocioConfigDatasourceProvider)
                      .guardar(config);
                  ref.invalidate(negocioConfigProvider);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta de sincronización con la nube (Paso 28, solo dueño).
///
/// Sin `--dart-define` de Supabase muestra el estado "no configurada"
/// (la app sigue 100% local). Con configuración: **login por email OTP**
/// (código de 6 dígitos al correo — Fase 29, sin Google Cloud), estado
/// del sync, última sincronización, sincronizar ahora, vinculación de
/// datos locales y cierre de sesión (avisando si hay pendientes).
class _SyncCard extends ConsumerStatefulWidget {
  const _SyncCard();

  @override
  ConsumerState<_SyncCard> createState() => _SyncCardState();
}

class _SyncCardState extends ConsumerState<_SyncCard> {
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _codigoCtrl = TextEditingController();

  /// Paso local del formulario OTP: true tras enviar el código (se
  /// combina con el estado del repositorio para no perder el paso si
  /// un reenvío falla). Se limpia al autenticar/cancelar.
  bool _mostrarCodigo = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _codigoCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!SupabaseConfig.isConfigured) {
      return const GlassCard(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.cloud_off_rounded, color: Colors.white38),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sincronización en la nube',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'No configurada en esta build. Se activa al compilar '
                      'con --dart-define=SUPABASE_URL=… '
                      'SUPABASE_ANON_KEY=…',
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
              _seccionSinSesion(sesion)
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

  // =========================================================================
  // Login por email OTP (Fase 29): correo → código de 6 dígitos
  // =========================================================================

  String _correoParaVerificar(EstadoSesion sesion) {
    final delEstado = sesion.email?.trim() ?? '';
    if (delEstado.isNotEmpty) return delEstado;
    return _emailCtrl.text.trim();
  }

  Future<void> _enviarCodigo() async {
    final ok = await ref
        .read(authStateProvider.notifier)
        .enviarCodigo(_emailCtrl.text);
    if (!mounted || !ok) return;
    setState(() {
      _mostrarCodigo = true;
      _codigoCtrl.clear();
    });
  }

  Future<void> _verificarCodigo(EstadoSesion sesion) async {
    final ok = await ref
        .read(authStateProvider.notifier)
        .verificarCodigo(
          _correoParaVerificar(sesion),
          _codigoCtrl.text.trim(),
        );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _mostrarCodigo = false;
        _codigoCtrl.clear();
      });
    }
  }

  Future<void> _cancelarEnvio() async {
    await ref.read(authStateProvider.notifier).cancelarEnvio();
    if (!mounted) return;
    setState(() {
      _mostrarCodigo = false;
      _codigoCtrl.clear();
    });
  }

  /// Sección sin sesión: formulario de correo o de código según el paso.
  Widget _seccionSinSesion(EstadoSesion sesion) {
    final cargando = sesion.estado == EstadoSesionEnum.cargando;
    final mostrarCodigo =
        _mostrarCodigo || sesion.estado == EstadoSesionEnum.codigoEnviado;
    final correo = _correoParaVerificar(sesion);
    final codigoValido = RegExp(r'^\d{6}$').hasMatch(_codigoCtrl.text.trim());

    final decoracion = InputDecoration(
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.06),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!mostrarCodigo) ...[
          const Text(
            'Ingresa tu correo. Te enviaremos un código de 6 dígitos '
            'para entrar (sin contraseña).',
            style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.35),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _emailCtrl,
            enabled: !cargando,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.send,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: decoracion.copyWith(
              labelText: 'Correo electrónico',
              labelStyle: const TextStyle(color: Colors.white54, fontSize: 12),
              hintText: 'tu@correo.com',
              hintStyle: const TextStyle(color: Colors.white24),
              prefixIcon: const Icon(
                Icons.mail_outline_rounded,
                color: Colors.white38,
                size: 20,
              ),
            ),
            onSubmitted: (_) {
              if (!cargando) _enviarCodigo();
            },
          ),
        ] else ...[
          Text(
            'Código enviado a $correo',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Revisa tu bandeja (y la carpeta de spam) y escribe el código '
            'de 6 dígitos.',
            style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.35),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _codigoCtrl,
            enabled: !cargando,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            maxLength: 6,
            textAlign: TextAlign.center,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: 6,
            ),
            decoration: decoracion.copyWith(
              counterText: '',
              labelText: 'Código de 6 dígitos',
              labelStyle: const TextStyle(color: Colors.white54, fontSize: 12),
              prefixIcon: const Icon(
                Icons.pin_rounded,
                color: Colors.white38,
                size: 20,
              ),
            ),
            onSubmitted: (_) {
              if (!cargando && codigoValido) _verificarCodigo(sesion);
            },
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: cargando ? null : _enviarCodigo,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Reenviar código'),
              ),
              TextButton.icon(
                onPressed: cargando ? null : _cancelarEnvio,
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('Cambiar correo'),
              ),
            ],
          ),
        ],
        if (sesion.error != null) ...[
          const SizedBox(height: 6),
          Text(
            sesion.error!,
            style: const TextStyle(
              color: AppTheme.accentDanger,
              fontSize: 11,
              height: 1.3,
            ),
          ),
        ],
        const SizedBox(height: 10),
        SizedBox(
          height: 44,
          child: cargando
              ? const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                )
              : FilledButton.icon(
                  onPressed: mostrarCodigo
                      ? (codigoValido ? () => _verificarCodigo(sesion) : null)
                      : _enviarCodigo,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentGreen,
                    foregroundColor: Colors.black,
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: Icon(
                    mostrarCodigo
                        ? Icons.verified_rounded
                        : Icons.mark_email_unread_rounded,
                    size: 20,
                  ),
                  label: Text(
                    mostrarCodigo
                        ? 'Verificar y entrar'
                        : 'Enviar código a mi correo',
                  ),
                ),
        ),
      ],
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
