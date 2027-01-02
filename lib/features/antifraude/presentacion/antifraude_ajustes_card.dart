import 'package:material_ui/material_ui.dart';

import 'package:fluxo_go/features/antifraude/plataforma/pago_detector_servicio.dart';

/// Tarjeta de activación del detector de pagos Yape/Plin (§5):
/// permiso especial de Acceso a notificaciones, exención de batería para
/// segundo plano y la nota de "ajustes restringidos" de Android 13+ para
/// APK instalados fuera de Play Store.
class AntifraudeAjustesCard extends StatefulWidget {
  const AntifraudeAjustesCard({super.key});

  @override
  State<AntifraudeAjustesCard> createState() => _AntifraudeAjustesCardState();
}

class _AntifraudeAjustesCardState extends State<AntifraudeAjustesCard>
    with WidgetsBindingObserver {
  final _detector = PagoDetectorServicio.instance;
  Map<String, bool> _estado = const {};
  bool _activo = true;
  int _detectadosSesion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activo = _detector.activo;
    _detector.pagos.listen((_) {
      if (mounted) setState(() => _detectadosSesion++);
    });
    _refrescar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refrescar();
  }

  Future<void> _refrescar() async {
    final e = await _detector.estadoPermisos();
    if (!mounted) return;
    setState(() => _estado = e);
  }

  bool get _notif => _estado['accesoNotificaciones'] == true;
  bool get _bateria => _estado['bateriaIgnorada'] == true;
  bool get _post => _estado['postNotificaciones'] == true;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_active_rounded,
                color: cs.primary,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Detector de pagos Yape / Plin',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Switch(
                value: _activo,
                onChanged: (v) async {
                  await _detector.setActivo(v);
                  if (mounted) setState(() => _activo = v);
                },
              ),
            ],
          ),
          Text(
            'Lee solo las notificaciones de Yape y los bancos permitidos '
            'para cerrar ventas y anunciar el pago por voz.',
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
          ),
          const SizedBox(height: 10),
          _PermisoFila(
            ok: _notif,
            titulo: 'Acceso a notificaciones',
            boton: _notif ? 'Concedido' : 'Activar',
            onTap: _notif
                ? null
                : () async {
                    await _detector.abrirAccesoNotificaciones();
                  },
          ),
          _PermisoFila(
            ok: _post,
            titulo: 'Permiso de notificaciones del sistema',
            boton: _post ? 'Concedido' : 'Ver',
            onTap: _post
                ? null
                : () async {
                    // El diálogo runtime lo gestiona el sistema; el botón de
                    // detalles de la app permite activarlo si se negó.
                    await _detector.abrirDetalleApp();
                  },
          ),
          _PermisoFila(
            ok: _bateria,
            titulo: 'Ejecución en segundo plano (batería)',
            boton: _bateria ? 'Protegida' : 'Permitir',
            onTap: _bateria ? null : () => _detector.solicitarIgnorarBateria(),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Si Android muestra el interruptor de acceso en gris: '
                    'Ajustes → Apps → Fluxo GO → ⋮ → “Permitir ajustes '
                    'restringidos”, y vuelve aquí a activarlo. El historial '
                    'de pagos se guarda en el almacenamiento privado de la '
                    'app; los respaldos y Excel usan el selector de archivos '
                    'del sistema (no necesitan permiso de carpetas).',
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 11.5,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_detectadosSesion > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Pagos detectados en esta sesión: $_detectadosSesion',
              style: TextStyle(
                color: cs.primary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PermisoFila extends StatelessWidget {
  const _PermisoFila({
    required this.ok,
    required this.titulo,
    required this.boton,
    required this.onTap,
  });

  final bool ok;
  final String titulo;
  final String boton;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 19,
            color: ok ? const Color(0xFF2E9E6B) : cs.outline,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              titulo,
              style: TextStyle(color: cs.onSurface, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(boton),
          ),
        ],
      ),
    );
  }
}
