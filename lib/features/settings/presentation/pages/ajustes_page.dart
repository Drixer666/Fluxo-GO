import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/constants/app_constants.dart';
import 'package:fluxo_go/core/animation/motion_prefs.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/ai_assistant/presentation/providers/ai_assistant_providers.dart';
import 'package:fluxo_go/features/ai_assistant/presentation/widgets/asistente_ia_config_card.dart';
import 'package:fluxo_go/features/antifraude/presentacion/antifraude_ajustes_card.dart';
import 'package:fluxo_go/features/voice/presentation/voz_ajustes_card.dart';
import 'package:fluxo_go/core/widgets/nube_pill.dart';
import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/presentation/providers/auth_providers.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import 'package:fluxo_go/features/sales/domain/services/esc_pos_ticket.dart';
import 'package:fluxo_go/features/backup/data/services/datos_exchange_service.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/features/settings/data/services/impresora_termica_service.dart';
import 'package:fluxo_go/features/settings/domain/entities/metodo_pago.dart';
import 'package:fluxo_go/features/settings/presentation/providers/impresora_providers.dart';
import 'package:fluxo_go/features/settings/presentation/providers/metodos_pago_providers.dart';
import 'package:fluxo_go/features/settings/presentation/providers/negocio_providers.dart';
import 'package:fluxo_go/features/settings/presentation/widgets/negocio_config_form.dart';
import 'package:fluxo_go/features/sync/domain/entities/estado_sync.dart';
import 'package:fluxo_go/features/sync/presentation/providers/sync_providers.dart';
import 'package:fluxo_go/features/users/presentation/providers/usuario_providers.dart';
import 'package:fluxo_go/features/users/presentation/widgets/pin_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:fluxo_go/core/animation/app_background.dart';

/// Pantalla de ajustes: sesión, información de la app y accesos rápidos.
class AjustesPage extends ConsumerStatefulWidget {
  const AjustesPage({super.key});

  @override
  ConsumerState<AjustesPage> createState() => _AjustesPageState();
}

class _AjustesPageState extends ConsumerState<AjustesPage> {
  static const TextStyle _estiloSub = TextStyle(
    fontSize: 12,
    color: AppTheme.textSecondary,
  );

  @override
  Widget build(BuildContext context) {
    final sesionLocal = ref.watch(usuarioSesionProvider);
    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _headerAjustes(),
                  const SizedBox(height: 12),
                  // Una sola tarjeta de cuenta/nube (spec §6.2): el
                  // bloque de correo OTP inline salió — vive en /cuenta.
                  _tarjetaCuenta(),
                  const SizedBox(height: 10),
                  _tarjetaUsuarioLocal(sesionLocal),
                  const SizedBox(height: 16),
                  const VozAjustesCard(),
                  const SizedBox(height: 16),
                  const AntifraudeAjustesCard(),
                  const SizedBox(height: 16),
                  _labelSeccion('NEGOCIO Y OPERACIÓN'),
                  const SizedBox(height: 8),
                  _tarjetaGrupo([
                    _filaAjuste(
                      icono: Icons.storefront_rounded,
                      colorIcono: AppTheme.mint,
                      fondoIcono: AppTheme.mintBgSoft,
                      titulo: 'Datos del negocio',
                      subtitulo: _subtituloNegocio(),
                      onTap: _mostrarSheetNegocio,
                    ),
                    _dividerGrupo(),
                    _filaAjuste(
                      icono: Icons.credit_card_rounded,
                      colorIcono: AppTheme.coral,
                      fondoIcono: AppTheme.coralBgSoft,
                      titulo: 'Medios de pago',
                      subtitulo: _subtituloMedios(),
                      onTap: _mostrarSheetMedios,
                    ),
                    _dividerGrupo(),
                    _filaAjuste(
                      icono: Icons.print_rounded,
                      colorIcono: AppTheme.mint,
                      fondoIcono: AppTheme.mintBgSoft,
                      titulo: 'Impresora térmica',
                      subtitulo: _subtituloImpresora(),
                      onTap: _mostrarSheetImpresora,
                    ),
                    _dividerGrupo(),
                    _filaAjuste(
                      icono: Icons.smart_toy_rounded,
                      colorIcono: AppTheme.coral,
                      fondoIcono: AppTheme.coralBgSoft,
                      titulo: 'Asistente IA',
                      subtitulo: _subtituloAsistente(),
                      onTap: _mostrarSheetAsistente,
                    ),
                  ]),
                  const SizedBox(height: 16),
                  _labelSeccion('REPORTES Y DATOS'),
                  const SizedBox(height: 8),
                  _tarjetaGrupo([
                    _filaNavegacion(
                      icono: Icons.receipt_long_rounded,
                      colorIcono: AppTheme.mint,
                      fondoIcono: AppTheme.mintBgSoft,
                      titulo: 'Historial de ventas',
                      subtitulo: 'Buscar, reimprimir o anular',
                      ruta: '/historial',
                    ),
                    _dividerGrupo(),
                    _filaNavegacion(
                      icono: Icons.bar_chart_rounded,
                      colorIcono: AppTheme.coral,
                      fondoIcono: AppTheme.coralBgSoft,
                      titulo: 'Reportes y gráficos',
                      subtitulo: 'Rentabilidad, horas pico, métodos',
                      ruta: '/reportes',
                    ),
                    _dividerGrupo(),
                    _filaAjuste(
                      icono: Icons.folder_open_rounded,
                      colorIcono: AppTheme.mint,
                      fondoIcono: AppTheme.mintBgSoft,
                      titulo: 'Exportar y respaldo',
                      subtitulo: const Text(
                        'CSV, Excel y backup local',
                        style: _estiloSub,
                      ),
                      onTap: _mostrarSheetExportar,
                    ),
                  ]),
                  const SizedBox(height: 16),
                  const _ThemeModeCard(),
                  const SizedBox(height: 10),
                  const _ReduceMotionCard(),
                  const SizedBox(height: 10),
                  // «Seguridad y PIN» (ex «Usuarios y roles»): intacto
                  // por indicación — misma entrada, mismo texto.
                  _tile(
                    context,
                    icon: Icons.admin_panel_settings_rounded,
                    titulo: 'Seguridad y PIN',
                    subtitulo: 'Bloqueo rápido del dueño',
                    ruta: '/usuarios',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // Rediseño 2027 §6 — piezas del header y las filas agrupadas
  // ===========================================================================

  Widget _headerAjustes() {
    return const Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Ajustes', style: AppTheme.tituloPantalla),
              const SizedBox(height: 3),
              Text(
                'FluxoGO · v${AppConstants.version} · ${AppConstants.packageName}',
                style: AppTheme.subtituloPantalla,
              ),
            ],
          ),
        ),
        const NubePill(),
      ],
    );
  }

  /// Tarjeta única de cuenta/nube: estado de la vinculación del dueño;
  /// tap → /cuenta (OTP, sincronizar, desvincular, vincular locales).
  Widget _tarjetaCuenta() {
    final sesion = ref.watch(authStateProvider);
    final estadoSync =
        ref.watch(syncStateProvider).valueOrNull ?? const EstadoSync();
    final negocio = ref.watch(negocioConfigProvider).valueOrNull;
    final nombre = (negocio?.nombre.trim().isNotEmpty ?? false)
        ? negocio!.nombre.trim()
        : 'Mi negocio';
    final (titulo, subtitulo) = switch (sesion.estado) {
      EstadoSesionEnum.autenticado => (
        '$nombre en la nube',
        estadoSync.ultimaSync != null
            ? 'Sincronizado · ${_haceUnRato(estadoSync.ultimaSync!)}'
            : 'Vinculado · listo para sincronizar',
      ),
      EstadoSesionEnum.noConfigurado => (
        'Nube no configurada',
        'Esta build no trae Supabase configurado (modo local).',
      ),
      _ => ('Vincular cuenta en la nube', 'Respalda con tu correo (OTP).'),
    };
    return InkWell(
      onTap: () => context.go('/cuenta'),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.borderSubtle),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.mintBgSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.cloud_done_rounded,
                color: AppTheme.mint,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitulo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _estiloSub,
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.textMuted,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  String _haceUnRato(DateTime fecha) {
    final diff = DateTime.now().difference(fecha.toLocal());
    if (diff.inMinutes < 1) return 'ahora mismo';
    if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'hace ${diff.inHours} h';
    return 'hace ${diff.inDays} d';
  }

  /// Sesión de usuario LOCAL (PIN) — atribución de ventas/caja/
  /// inventario. Lógica intacta; solo el look cambió.
  Widget _tarjetaUsuarioLocal(sesionLocal) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: sesionLocal == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.person_off_rounded, color: AppTheme.textMuted),
                    SizedBox(width: 8),
                    Text(
                      'Sin usuario local activo',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Identifícate para atribuir ventas, caja e inventario a '
                  'un usuario real.',
                  style: _estiloSub,
                ),
                const SizedBox(height: 10),
                FilledButton.tonalIcon(
                  onPressed: () => mostrarDialogoPin(
                    context,
                    ref,
                    titulo: 'Iniciar sesión',
                    motivo: 'Identifícate con tu usuario y PIN',
                  ),
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: const Text('Iniciar sesión'),
                ),
              ],
            )
          : Row(
              children: [
                const Icon(Icons.verified_user_rounded, color: AppTheme.mint),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sesión: ${sesionLocal.usuario.username}',
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Rol: ${sesionLocal.usuario.rol}',
                        style: _estiloSub.copyWith(color: AppTheme.coral),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () {
                    ref.read(usuarioSesionProvider.notifier).cerrarSesion();
                  },
                  child: const Text('Cerrar sesión'),
                ),
              ],
            ),
    );
  }

  Widget _labelSeccion(String texto) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 2),
      child: Text(texto, style: AppTheme.labelSeccion),
    );
  }

  Widget _tarjetaGrupo(List<Widget> filas) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: filas),
    );
  }

  Widget _dividerGrupo() {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 14),
      color: AppTheme.borderSubtle,
    );
  }

  /// Fila compacta de grupo: ícono 36×36 radio 12 + título + subtítulo
  /// dinámico + chevron.
  Widget _filaAjuste({
    required IconData icono,
    required Color colorIcono,
    required Color fondoIcono,
    required String titulo,
    required Widget subtitulo,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: fondoIcono,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(icono, size: 18, color: colorIcono),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  subtitulo,
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppTheme.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _filaNavegacion({
    required IconData icono,
    required Color colorIcono,
    required Color fondoIcono,
    required String titulo,
    required String subtitulo,
    required String ruta,
  }) {
    return _filaAjuste(
      icono: icono,
      colorIcono: colorIcono,
      fondoIcono: fondoIcono,
      titulo: titulo,
      subtitulo: Text(subtitulo, style: _estiloSub),
      onTap: () => context.go(ruta),
    );
  }

  // --- Subtítulos dinámicos ------------------------------------------------

  Widget _subtituloNegocio() {
    final negocio = ref.watch(negocioConfigProvider).valueOrNull;
    final nombre = (negocio?.nombre.trim().isNotEmpty ?? false)
        ? negocio!.nombre.trim()
        : 'Sin nombre';
    final conLogo = negocio?.logoRuta != null && negocio!.logoRuta!.isNotEmpty;
    return Text(
      '$nombre · ${negocio?.simboloMoneda ?? 'S/'}'
      '${conLogo ? ' · logo' : ''}',
      style: _estiloSub,
    );
  }

  Widget _subtituloMedios() {
    final medios = ref.watch(metodosActivosProvider).valueOrNull ?? const [];
    if (medios.isEmpty) {
      return const Text('Sin medios activos', style: _estiloSub);
    }
    final predetes = medios.where((m) => m.esPredeterminado).toList();
    return Text(
      '${medios.length} activos'
      '${predetes.isEmpty ? '' : ' · Predet: ${predetes.first.nombre}'}',
      style: _estiloSub,
    );
  }

  Widget _subtituloImpresora() {
    final cfg = ref.watch(impresoraConfigProvider).valueOrNull;
    if (cfg == null) {
      return const Text('Sin configurar', style: _estiloSub);
    }
    return Text(
      '${cfg.anchoMm} mm · Auto-imprimir '
      '${cfg.autoImprimir ? 'activo' : 'desactivado'}',
      style: _estiloSub,
    );
  }

  Widget _subtituloAsistente() {
    return FutureBuilder<String>(
      future: ref.watch(resumenIaProvider.future),
      builder: (context, snap) => Text(
        snap.data ?? (snap.hasError ? 'Sin configurar' : 'Cargando…'),
        style: _estiloSub,
      ),
    );
  }

  // --- Modales de las filas -------------------------------------------------

  Future<void> _mostrarSheetContenido(Widget contenido) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.9,
            ),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: contenido,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _mostrarSheetNegocio() => _mostrarSheetContenido(const _NegocioCard());

  void _mostrarSheetMedios() =>
      _mostrarSheetContenido(const _MetodosPagoCard());

  void _mostrarSheetImpresora() =>
      _mostrarSheetContenido(const _ImpresoraCard());

  void _mostrarSheetAsistente() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.9,
            ),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        context.push('/asistente');
                      },
                      icon: const Icon(Icons.smart_toy_rounded, size: 18),
                      label: const Text('Abrir chat del Asistente'),
                    ),
                    const SizedBox(height: 12),
                    const AsistenteIaConfigCard(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _mostrarSheetExportar() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.9,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.backup_rounded,
                      color: AppTheme.mint,
                    ),
                    title: const Text(
                      'Backup y restauración (ZIP)',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Copia completa local con SHA-256',
                      style: _estiloSub,
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppTheme.textMuted,
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      context.go('/backup');
                    },
                  ),
                  Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    color: AppTheme.borderSubtle,
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8, left: 4),
                          child: Text(
                            'EXPORTAR CSV / EXCEL',
                            style: AppTheme.labelSeccion,
                          ),
                        ),
                        const _ExportarCard(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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
            style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w700),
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
                isDark
                    ? 'Modo Noche (Grafito & Cobre)'
                    : 'Modo Día (Papel & Tinta)',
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
              secondary: Icon(Icons.speed_rounded, color: cs.secondary),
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

/// Tarjeta de medios de pago configurables (Fase 2): crear, renombrar,
/// activar/desactivar, reordenar y elegir el predeterminado. Los cambios
/// sincronizan a Supabase solos (triggers de la cola).
class _MetodosPagoCard extends ConsumerWidget {
  const _MetodosPagoCard();

  static const List<(String, String)> _grupos = [
    ('efectivo', 'Efectivo'),
    ('digital', 'Digital'),
    ('tarjeta', 'Tarjeta'),
    ('transferencia', 'Transferencia'),
    ('otro', 'Otro'),
  ];

  static String _etiquetaGrupo(String grupo) {
    for (final (cod, nom) in _grupos) {
      if (cod == grupo) return nom;
    }
    return grupo;
  }

  static IconData _iconoGrupo(String grupo) {
    switch (grupo) {
      case 'efectivo':
        return Icons.payments_rounded;
      case 'digital':
        return Icons.qr_code_2_rounded;
      case 'tarjeta':
        return Icons.credit_card_rounded;
      case 'transferencia':
        return Icons.swap_horiz_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  void _invalidar(WidgetRef ref) {
    ref.invalidate(metodosPagoProvider);
    ref.invalidate(metodosActivosProvider);
    ref.invalidate(etiquetasMetodoProvider);
  }

  Future<void> _renombrar(
    BuildContext context,
    WidgetRef ref,
    MetodoPago metodo,
  ) async {
    final ctrl = TextEditingController(text: metodo.nombre);
    final nuevo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renombrar medio de pago'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nombre visible'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (nuevo == null || nuevo.isEmpty || metodo.id == null) return;
    await ref
        .read(metodosPagoDatasourceProvider)
        .actualizar(metodo.id!, nombre: nuevo);
    _invalidar(ref);
  }

  Future<void> _crear(BuildContext context, WidgetRef ref) async {
    final nombreCtrl = TextEditingController();
    var grupo = 'digital';
    var requiere = true;
    var afecta = false;
    final datos = await showDialog<(String, String, bool, bool)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Nuevo medio de pago'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: nombreCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nombre (ej. Yape, Tarjeta)',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: grupo,
                decoration: const InputDecoration(labelText: 'Grupo'),
                items: [
                  for (final (cod, nom) in _grupos)
                    DropdownMenuItem<String>(value: cod, child: Text(nom)),
                ],
                onChanged: (v) {
                  if (v != null) setLocal(() => grupo = v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Pide referencia'),
                value: requiere,
                onChanged: (v) => setLocal(() => requiere = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Afecta caja física (efectivo)'),
                value: afecta,
                onChanged: (v) => setLocal(() => afecta = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, (
                nombreCtrl.text.trim(),
                grupo,
                requiere,
                afecta,
              )),
              child: const Text('Crear'),
            ),
          ],
        ),
      ),
    );
    nombreCtrl.dispose();
    if (datos == null || datos.$1.isEmpty) return;
    await ref
        .read(metodosPagoDatasourceProvider)
        .crear(
          nombre: datos.$1,
          grupo: datos.$2,
          requiereReferencia: datos.$3,
          afectaCajaFisica: datos.$4,
        );
    _invalidar(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final async = ref.watch(metodosPagoProvider);
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.payments_rounded, color: cs.primary, size: 22),
                const SizedBox(width: 8),
                Text(
                  'Medios de pago',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            async.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              ),
              error: (e, _) => Text(
                'No se pudieron cargar los medios de pago.',
                style: TextStyle(color: cs.error, fontSize: 12),
              ),
              data: (metodos) => Column(
                children: [
                  for (var i = 0; i < metodos.length; i++) ...[
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          child: Icon(
                            _iconoGrupo(metodos[i].grupo),
                            size: 18,
                            color: cs.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: () => _renombrar(context, ref, metodos[i]),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  metodos[i].nombre,
                                  style: TextStyle(
                                    color: cs.onSurface,
                                    fontWeight: metodos[i].esPredeterminado
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${_etiquetaGrupo(metodos[i].grupo)}'
                                  '${metodos[i].esPredeterminado ? ' · Predeterminado' : ''}',
                                  style: TextStyle(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Predeterminado',
                          icon: Icon(
                            metodos[i].esPredeterminado
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            color: metodos[i].esPredeterminado
                                ? AppTheme.accentCyan
                                : Colors.white38,
                          ),
                          onPressed: metodos[i].id == null
                              ? null
                              : () async {
                                  await ref
                                      .read(metodosPagoDatasourceProvider)
                                      .marcarPredeterminado(metodos[i].id!);
                                  _invalidar(ref);
                                },
                        ),
                        IconButton(
                          tooltip: 'Subir',
                          icon: const Icon(
                            Icons.arrow_upward_rounded,
                            size: 18,
                          ),
                          onPressed: (i == 0 || metodos[i].id == null)
                              ? null
                              : () async {
                                  await ref
                                      .read(metodosPagoDatasourceProvider)
                                      .mover(metodos[i].id!, -1);
                                  _invalidar(ref);
                                },
                        ),
                        IconButton(
                          tooltip: 'Bajar',
                          icon: const Icon(
                            Icons.arrow_downward_rounded,
                            size: 18,
                          ),
                          onPressed:
                              (i == metodos.length - 1 || metodos[i].id == null)
                              ? null
                              : () async {
                                  await ref
                                      .read(metodosPagoDatasourceProvider)
                                      .mover(metodos[i].id!, 1);
                                  _invalidar(ref);
                                },
                        ),
                        Switch(
                          value: metodos[i].activo,
                          onChanged: metodos[i].id == null
                              ? null
                              : (v) async {
                                  await ref
                                      .read(metodosPagoDatasourceProvider)
                                      .actualizar(metodos[i].id!, activo: v);
                                  _invalidar(ref);
                                },
                        ),
                      ],
                    ),
                    if (i < metodos.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 42,
              child: FilledButton.tonalIcon(
                onPressed: () => _crear(context, ref),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nuevo medio de pago'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta de impresora térmica Bluetooth (Fase 2.3): elegir de los
/// dispositivos emparejados, ancho de papel 58/80 mm e impresión de
/// prueba. La configuración vive en este dispositivo (SharedPreferences).
class _ImpresoraCard extends ConsumerWidget {
  const _ImpresoraCard();

  Future<void> _elegir(BuildContext context, WidgetRef ref) async {
    final servicio = ref.read(impresoraTermicaServiceProvider);
    final futuros = servicio.emparejados();
    BluetoothInfo? elegido;
    var ancho = 80;
    final guardar = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Impresora térmica'),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FutureBuilder<List<BluetoothInfo>>(
                  future: futuros,
                  builder: (ctx2, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snap.hasError) {
                      return Text(
                        '${snap.error}',
                        style: const TextStyle(color: AppTheme.accentDanger),
                      );
                    }
                    final dispositivos = snap.data ?? const [];
                    if (dispositivos.isEmpty) {
                      return const Text(
                        'Sin dispositivos emparejados. Empareja la '
                        'impresora desde los ajustes de Bluetooth de '
                        'Android y vuelve a intentar.',
                      );
                    }
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final d in dispositivos)
                          ListTile(
                            leading: const Icon(Icons.bluetooth_rounded),
                            title: Text(d.name),
                            subtitle: Text(d.macAdress),
                            selected: elegido?.macAdress == d.macAdress,
                            onTap: () => setLocal(() => elegido = d),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'Ancho de papel',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 58, label: Text('58 mm')),
                    ButtonSegment(value: 80, label: Text('80 mm')),
                  ],
                  selected: {ancho},
                  onSelectionChanged: (sel) =>
                      setLocal(() => ancho = sel.first),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: elegido == null
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true || elegido == null || !context.mounted) return;
    // Conserva el modo auto-imprimir al re-elegir impresora.
    final previa = await servicio.leerConfig();
    await servicio.guardarConfig(
      ImpresoraConfig(
        mac: elegido!.macAdress,
        nombre: elegido!.name,
        anchoMm: ancho,
        autoImprimir: previa?.autoImprimir ?? false,
      ),
    );
    ref.invalidate(impresoraConfigProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Impresora guardada: ${elegido!.name}')),
    );
  }

  Future<void> _prueba(BuildContext context, WidgetRef ref) async {
    final servicio = ref.read(impresoraTermicaServiceProvider);
    final cfg = await servicio.leerConfig();
    if (!context.mounted) return;
    if (cfg == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Primero elige una impresora.')),
      );
      return;
    }
    final negocio = ref.read(negocioConfigProvider).valueOrNull;
    try {
      final bytes = await EscPosTicketBuilder(anchoMm: cfg.anchoMm).buildPrueba(
        nombreNegocio: negocio?.nombre,
        logoRuta: negocio?.logoRuta,
      );
      await servicio.imprimir(bytes, cfg);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Prueba enviada a la impresora.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('No se pudo imprimir: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final asyncCfg = ref.watch(impresoraConfigProvider);
    final cfg = asyncCfg.valueOrNull;
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.print_rounded, color: cs.primary, size: 22),
                const SizedBox(width: 8),
                Text(
                  'Impresora térmica',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              asyncCfg.isLoading
                  ? 'Cargando configuración…'
                  : cfg == null
                  ? 'Sin impresora configurada. Empareja tu impresora '
                        'Bluetooth (58/80 mm) desde Android y elígela aquí.'
                  : '${cfg.nombre} · ${cfg.anchoMm} mm · ${cfg.mac}',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: FilledButton.tonalIcon(
                      onPressed: () => _elegir(context, ref),
                      icon: const Icon(Icons.bluetooth_rounded, size: 18),
                      label: const Text('Elegir impresora'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: OutlinedButton.icon(
                      onPressed: cfg == null
                          ? null
                          : () => _prueba(context, ref),
                      icon: const Icon(Icons.print_rounded, size: 18),
                      label: const Text('Prueba'),
                    ),
                  ),
                ),
              ],
            ),
            // Fase 6.3 — modo supermercado: auto-imprimir al cobrar.
            if (cfg != null) ...[
              const Divider(height: 20),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Auto-imprimir al cobrar',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Al finalizar la venta el ticket sale directo a la '
                  'impresora (sin diálogo ni permisos extra). Si la '
                  'impresora está apagada o fuera de rango, la venta no '
                  'se afecta: aviso breve y reimpresión desde el '
                  'historial.',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11),
                ),
                value: cfg.autoImprimir,
                onChanged: (v) => _cambiarAutoImprimir(context, ref, cfg, v),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _cambiarAutoImprimir(
    BuildContext context,
    WidgetRef ref,
    ImpresoraConfig cfg,
    bool valor,
  ) async {
    final servicio = ref.read(impresoraTermicaServiceProvider);
    await servicio.guardarConfig(
      ImpresoraConfig(
        mac: cfg.mac,
        nombre: cfg.nombre,
        anchoMm: cfg.anchoMm,
        autoImprimir: valor,
      ),
    );
    ref.invalidate(impresoraConfigProvider);
  }
}

/// Tarjeta de exportación de datos (Fase 3.4): datasets en CSV/XLSX
/// compartibles con share_plus. Ventas pide rango de fechas.
class _ExportarCard extends ConsumerWidget {
  const _ExportarCard();

  Future<(DateTime, DateTime)?> _elegirRango(BuildContext context) async {
    final ahora = DateTime.now();
    var desde = DateTime(ahora.year, ahora.month, 1);
    var hasta = DateTime(ahora.year, ahora.month, ahora.day);
    return showDialog<(DateTime, DateTime)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Rango de fechas'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.calendar_month_rounded),
                title: const Text('Desde'),
                subtitle: Text(
                  '${desde.day.toString().padLeft(2, '0')}/'
                  '${desde.month.toString().padLeft(2, '0')}/${desde.year}',
                ),
                onTap: () async {
                  final f = await showDatePicker(
                    context: ctx,
                    initialDate: desde,
                    firstDate: DateTime(2020),
                    lastDate: hasta,
                  );
                  if (f != null) setLocal(() => desde = f);
                },
              ),
              ListTile(
                leading: const Icon(Icons.calendar_month_rounded),
                title: const Text('Hasta'),
                subtitle: Text(
                  '${hasta.day.toString().padLeft(2, '0')}/'
                  '${hasta.month.toString().padLeft(2, '0')}/${hasta.year}',
                ),
                onTap: () async {
                  final f = await showDatePicker(
                    context: ctx,
                    initialDate: hasta,
                    firstDate: desde,
                    lastDate: DateTime(2100),
                  );
                  if (f != null) setLocal(() => hasta = f);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, (desde, hasta)),
              child: const Text('Exportar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportar(
    BuildContext context,
    WidgetRef ref,
    String titulo,
    String clave,
  ) async {
    final servicio = DatosExchangeService(ref.read(appDatabaseProvider));
    final List<List<Object?>> filas;
    final String base;
    try {
      switch (clave) {
        case 'productos':
          filas = await servicio.filasProductos();
          base = 'productos';
        case 'ventas':
          final rango = await _elegirRango(context);
          if (rango == null || !context.mounted) return;
          filas = await servicio.filasVentas(desde: rango.$1, hasta: rango.$2);
          base = 'ventas';
        case 'movimientos':
          filas = await servicio.filasMovimientos();
          base = 'movimientos';
        case 'clientes':
          filas = await servicio.filasClientesFiados();
          base = 'clientes_fiados';
        case 'gastos':
          filas = await servicio.filasGastos();
          base = 'gastos';
        default:
          filas = await servicio.filasCortes();
          base = 'cortes';
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo preparar la exportación: $e')),
        );
      }
      return;
    }
    if (!context.mounted) return;
    final esXlsx = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Exportar $titulo'),
        content: const Text('Elige el formato del archivo:'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CSV'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Excel (.xlsx)'),
          ),
        ],
      ),
    );
    if (esXlsx == null || !context.mounted) return;
    try {
      await servicio.exportarYCompartir(
        nombreBase: base,
        filas: filas,
        esXlsx: esXlsx,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('No se pudo exportar: $e')));
      }
    }
  }

  Widget _boton(
    BuildContext context,
    WidgetRef ref,
    IconData icono,
    String etiqueta,
    String clave,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: double.infinity,
        height: 44,
        child: FilledButton.tonalIcon(
          onPressed: () => _exportar(context, ref, etiqueta, clave),
          icon: Icon(icono, size: 18),
          label: Text(etiqueta),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.upload_file_rounded, color: cs.primary, size: 22),
                const SizedBox(width: 8),
                Text(
                  'Exportar datos',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Descarga tus datos en CSV o Excel para revisarlos fuera '
              'de la app. Los productos también se importan desde el '
              'catálogo.',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 12),
            _boton(
              context,
              ref,
              Icons.inventory_2_rounded,
              'Productos',
              'productos',
            ),
            _boton(
              context,
              ref,
              Icons.receipt_long_rounded,
              'Ventas por fechas',
              'ventas',
            ),
            _boton(
              context,
              ref,
              Icons.swap_horiz_rounded,
              'Movimientos de inventario',
              'movimientos',
            ),
            _boton(
              context,
              ref,
              Icons.people_rounded,
              'Clientes y fiados',
              'clientes',
            ),
            _boton(
              context,
              ref,
              Icons.money_off_rounded,
              'Gastos de caja',
              'gastos',
            ),
            _boton(
              context,
              ref,
              Icons.summarize_rounded,
              'Cortes de caja',
              'cortes',
            ),
          ],
        ),
      ),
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
                  // Fase 6.2: subir el logo al bucket privado de
                  // Supabase Storage (si hay sesión). Nunca bloquea:
                  // sin nube, el logo queda solo en este dispositivo.
                  final logo = config.logoRuta;
                  if (logo != null && logo.isNotEmpty) {
                    final remota = await ref
                        .read(logoStorageServiceProvider)
                        .subirLogoLocal(logo);
                    if (remota != null) {
                      await ref
                          .read(negocioConfigDatasourceProvider)
                          .guardarRutaLogoStorage(remota);
                    }
                  }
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
