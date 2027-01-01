import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/core/constants/app_constants.dart';
import 'package:fluxo_go/core/animation/motion_prefs.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/ai_assistant/presentation/widgets/asistente_ia_config_card.dart';
import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/domain/usecases/cerrar_sesion.dart';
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
                                      motivo:
                                          'Identifícate con tu usuario '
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
                                    ref
                                        .read(usuarioSesionProvider.notifier)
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
                  const _MetodosPagoCard(),
                  const SizedBox(height: 16),
                  const _ImpresoraCard(),
                  const SizedBox(height: 16),
                  const AsistenteIaConfigCard(),
                  const SizedBox(height: 16),
                  const _ExportarCard(),
                  const SizedBox(height: 16),
                  const _ThemeModeCard(),
                  const SizedBox(height: 10),
                  const _ReduceMotionCard(),
                  const SizedBox(height: 10),
                  // Solo accesos que NO están en la barra inferior
                  // (POS/Caja/Inventario/Clientes/Asistente son tabs):
                  // fix 01-ene-2027, sin duplicados.
                  _tile(
                    context,
                    icon: Icons.mark_email_read_rounded,
                    titulo: 'Correo y vinculación',
                    subtitulo: 'Acceso OTP a la nube del negocio',
                    ruta: '/cuenta',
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
                    subtitulo: 'Totales por método, top productos y caja',
                    ruta: '/reportes',
                  ),
                  _tile(
                    context,
                    icon: Icons.admin_panel_settings_rounded,
                    titulo: 'Seguridad y PIN',
                    subtitulo: 'Bloqueo rápido del dueño',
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
                            style: TextStyle(
                              color: Colors.white70,
                              height: 1.4,
                            ),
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
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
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
                        onPressed:
                            syncEstado.estado == EstadoSyncEnum.sincronizando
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
        .verificarCodigo(_correoParaVerificar(sesion), _codigoCtrl.text.trim());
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
