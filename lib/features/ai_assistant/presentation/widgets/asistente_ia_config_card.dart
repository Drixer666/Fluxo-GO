import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/ai_assistant/presentation/providers/ai_assistant_providers.dart';
import 'package:fluxo_go/features/ai_assistant/presentation/widgets/modelo_catalogo_sheet.dart';

/// Tarjeta "Asistente IA" de Ajustes (Fase 5): clave de API de NVIDIA
/// NIM (guardada en el almacenamiento seguro del sistema, nunca
/// hardcodeada), modelo seleccionado con acceso al catálogo y aviso de
/// que el historial del chat es local.
///
/// Prioridad de clave: la guardada en el dispositivo (editable/borrable
/// aquí) > la de compilación `--dart-define=NVIDIA_NIM_API_KEY` >
/// asistente desactivado.
class AsistenteIaConfigCard extends ConsumerStatefulWidget {
  const AsistenteIaConfigCard({super.key});

  @override
  ConsumerState<AsistenteIaConfigCard> createState() =>
      _AsistenteIaConfigCardState();
}

class _AsistenteIaConfigCardState extends ConsumerState<AsistenteIaConfigCard> {
  final _ctrl = TextEditingController();

  bool _cargando = true;
  bool _guardando = false;
  String? _modelo;

  /// 'guardada' (secure storage) | 'build' (dart-define) | 'ninguna'.
  String _origenClave = 'ninguna';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final config = ref.read(aiAssistantConfigServiceProvider);
    final guardada = await config.claveGuardada();
    final modelo = await config.modeloSeleccionado();
    if (!mounted) return;
    final hayGuardada = guardada != null && guardada.trim().isNotEmpty;
    setState(() {
      _modelo = modelo;
      _origenClave = hayGuardada
          ? 'guardada'
          : (config.hayClaveBuild ? 'build' : 'ninguna');
      _cargando = false;
    });
  }

  void _snack(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  Future<void> _guardarClave() async {
    final texto = _ctrl.text.trim();
    if (texto.isEmpty) {
      _snack('Escribe primero la clave de NVIDIA NIM.');
      return;
    }
    setState(() => _guardando = true);
    await ref.read(aiAssistantConfigServiceProvider).guardarClave(texto);
    _ctrl.clear();
    await _cargar();
    if (mounted) _snack('Clave guardada en este dispositivo.');
  }

  Future<void> _borrarClave() async {
    final config = ref.read(aiAssistantConfigServiceProvider);
    await config.borrarClave();
    await _cargar();
    if (!mounted) return;
    _snack(
      config.hayClaveBuild
          ? 'Clave borrada; se usará la incluida en la compilación.'
          : 'Clave borrada; el Asistente IA queda desactivado.',
    );
  }

  Future<void> _elegirModelo() async {
    final config = ref.read(aiAssistantConfigServiceProvider);
    final elegido = await ModeloCatalogoSheet.abrir(
      context,
      config: config,
      modeloActual: _modelo,
    );
    if (elegido != null) setState(() => _modelo = elegido);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (colorEstado, textoEstado) = switch (_origenClave) {
      'guardada' => (
        AppTheme.accentGreen,
        'Clave guardada en este dispositivo (almacenamiento seguro).',
      ),
      'build' => (
        AppTheme.accentCyan,
        'Usando la clave incluida en la compilación '
            '(--dart-define). Puedes guardar otra aquí para cambiarla.',
      ),
      _ => (
        AppTheme.accentWarning,
        'Sin clave: el Asistente IA está desactivado. Pide una en '
            'build.nvidia.com y pégala abajo.',
      ),
    };

    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.smart_toy_rounded, color: cs.primary, size: 22),
                const SizedBox(width: 8),
                Text(
                  'Asistente IA',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Chat con IA sobre los datos de tu negocio (solo lectura), '
              'con NVIDIA NIM.',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
            ),
            if (_cargando)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              )
            else ...[
              const SizedBox(height: 12),
              // --- Estado de la clave ---
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _origenClave == 'ninguna'
                        ? Icons.key_off_rounded
                        : Icons.verified_user_rounded,
                    size: 16,
                    color: colorEstado,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      textoEstado,
                      style: TextStyle(color: colorEstado, fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // --- Campo de clave ---
              TextField(
                controller: _ctrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Clave de API de NVIDIA NIM',
                  helperText: 'Se guarda cifrada en este dispositivo.',
                  isDense: true,
                ),
                style: TextStyle(color: cs.onSurface),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _guardando ? null : _guardarClave,
                    icon: _guardando
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_rounded, size: 16),
                    label: Text(_guardando ? 'Guardando…' : 'Guardar clave'),
                  ),
                  const SizedBox(width: 8),
                  if (_origenClave == 'guardada')
                    OutlinedButton.icon(
                      onPressed: _borrarClave,
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      label: const Text('Borrar'),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              // --- Modelo ---
              Row(
                children: [
                  const Icon(
                    Icons.memory_rounded,
                    size: 16,
                    color: AppTheme.accentCyan,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _modelo == null ? 'Sin modelo seleccionado' : _modelo!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _modelo == null
                            ? AppTheme.accentWarning
                            : cs.onSurface,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _elegirModelo,
                    icon: const Icon(Icons.list_alt_rounded, size: 16),
                    label: const Text('Elegir modelo'),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: _elegirModelo,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Actualizar catálogo'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'El historial del chat se guarda solo en este dispositivo '
                '(no se sincroniza con la nube) y puedes borrarlo desde '
                'la pantalla Asistente.',
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
