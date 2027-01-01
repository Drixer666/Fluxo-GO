import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/ai_assistant/data/datasources/nim_client.dart';
import 'package:fluxo_go/features/ai_assistant/data/services/nim_diagnostics.dart';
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
///
/// Robustez (fix 01-ene-2027): toda operación de almacenamiento/red va
/// con timeout y try/catch/finally — el botón nunca queda trabado en
/// "Guardando…". El guardado de la clave (instantáneo) está SEPARADO de
/// la descarga del catálogo ("Cargando catálogo…"), que muestra su error
/// real dentro de la tarjeta.
class AsistenteIaConfigCard extends ConsumerStatefulWidget {
  const AsistenteIaConfigCard({super.key});

  @override
  ConsumerState<AsistenteIaConfigCard> createState() =>
      _AsistenteIaConfigCardState();
}

class _AsistenteIaConfigCardState extends ConsumerState<AsistenteIaConfigCard> {
  final _ctrl = TextEditingController();

  /// Timeout de operaciones locales (secure storage / preferences).
  static const Duration _kTimeoutLocal = Duration(seconds: 15);

  bool _cargando = true;
  bool _guardando = false;
  bool _cargandoCatalogo = false;
  String? _modelo;
  int? _cantidadCatalogo;
  DateTime? _fechaCatalogo;
  String? _error;
  bool _diagnosticando = false;
  List<String>? _diagnostico;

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
    try {
      final config = ref.read(aiAssistantConfigServiceProvider);
      final guardada = await config.claveGuardada().timeout(_kTimeoutLocal);
      final modelo = await config.modeloSeleccionado().timeout(_kTimeoutLocal);
      final catalogo = await config.catalogoCache().timeout(_kTimeoutLocal);
      final fecha = await config.fechaActualizacionCatalogo().timeout(
        _kTimeoutLocal,
      );
      if (!mounted) return;
      final hayGuardada = guardada != null && guardada.trim().isNotEmpty;
      setState(() {
        _modelo = modelo;
        _origenClave = hayGuardada
            ? 'guardada'
            : (config.hayClaveBuild ? 'build' : 'ninguna');
        _cantidadCatalogo = catalogo.isEmpty ? null : catalogo.length;
        _fechaCatalogo = fecha;
        _error = null;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'No se pudo leer la configuración local: $e';
      });
    }
  }

  void _snack(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  /// Guarda la clave (instantáneo, con timeout) y descarga el catálogo
  /// como paso SEPARADO. `finally` garantiza que el botón vuelva a su
  /// estado pase lo que pase.
  Future<void> _guardarClave() async {
    final texto = _ctrl.text.trim();
    if (texto.isEmpty) {
      _snack('Escribe primero la clave de NVIDIA NIM.');
      return;
    }
    setState(() => _guardando = true);
    try {
      await ref
          .read(aiAssistantConfigServiceProvider)
          .guardarClave(texto)
          .timeout(_kTimeoutLocal);
      _ctrl.clear();
      await _cargar();
      // La pantalla Asistente (viva desde el arranque del shell) se
      // entera del cambio y deja de mostrarse bloqueada.
      ref.read(configIaVersionProvider.notifier).state++;
      if (mounted) _snack('Clave guardada en este dispositivo.');
      await _precargarCatalogo();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'No se pudo guardar la clave: $e');
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  /// Descarga y cachea el catálogo de modelos tras guardar la clave.
  /// Estado propio ("Cargando catálogo…"): errores reales en español
  /// dentro de la tarjeta, sin spinners infinitos.
  Future<void> _precargarCatalogo() async {
    if (_cargandoCatalogo) return;
    setState(() {
      _cargandoCatalogo = true;
      _error = null;
    });
    NimClient? cliente;
    try {
      cliente = await ref
          .read(aiAssistantConfigServiceProvider)
          .crearCliente()
          .timeout(_kTimeoutLocal);
      if (cliente == null) return;
      // listarModelos ya trae su propio timeout interno (30 s); el
      // timeout explícito acota también la decodificación/caché.
      final modelos = await cliente.listarModelos().timeout(
        const Duration(seconds: 40),
      );
      await ref
          .read(aiAssistantConfigServiceProvider)
          .guardarCatalogo(modelos)
          .timeout(_kTimeoutLocal);
      final fecha = await ref
          .read(aiAssistantConfigServiceProvider)
          .fechaActualizacionCatalogo()
          .timeout(_kTimeoutLocal);
      if (!mounted) return;
      setState(() {
        _cantidadCatalogo = modelos.isEmpty ? null : modelos.length;
        _fechaCatalogo = fecha;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'No se pudo cargar el catálogo: $e');
      }
      // Caída de conexión: diagnóstico automático (DNS/TCP) para
      // distinguir permiso, DNS del teléfono o bloqueo del dominio.
      if (e is NimException && e.esSinConexion) {
        await _probarConexion(automatico: true);
      }
    } finally {
      cliente?.cerrar();
      if (mounted) setState(() => _cargandoCatalogo = false);
    }
  }

  /// Diagnóstico de red en 3 pasos (DNS control, DNS destino, TCP 443)
  /// con detalle técnico por línea. Se ofrece como botón y corre solo
  /// cuando la descarga del catálogo cae por conexión.
  Future<void> _probarConexion({bool automatico = false}) async {
    if (_diagnosticando) return;
    setState(() {
      _diagnosticando = true;
      if (!automatico) _diagnostico = null;
    });
    try {
      final lineas = await NimDiagnostics.ejecutar();
      if (mounted) setState(() => _diagnostico = lineas);
    } catch (e) {
      if (mounted) {
        setState(() => _diagnostico = ['Diagnóstico falló: $e']);
      }
    } finally {
      if (mounted) setState(() => _diagnosticando = false);
    }
  }

  Future<void> _borrarClave() async {
    final config = ref.read(aiAssistantConfigServiceProvider);
    setState(() => _guardando = true);
    try {
      await config.borrarClave().timeout(_kTimeoutLocal);
      await _cargar();
      ref.read(configIaVersionProvider.notifier).state++;
      if (!mounted) return;
      _snack(
        config.hayClaveBuild
            ? 'Clave borrada; se usará la incluida en la compilación.'
            : 'Clave borrada; el Asistente IA queda desactivado.',
      );
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'No se pudo borrar la clave: $e');
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _elegirModelo() async {
    final config = ref.read(aiAssistantConfigServiceProvider);
    final elegido = await ModeloCatalogoSheet.abrir(
      context,
      config: config,
      modeloActual: _modelo,
    );
    if (elegido != null) {
      setState(() => _modelo = elegido);
      ref.read(configIaVersionProvider.notifier).state++;
    }
  }

  String _fmtFecha(DateTime? f) {
    if (f == null) return 'nunca';
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(f.day)}/${dos(f.month)} ${dos(f.hour)}:${dos(f.minute)}';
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
                      onPressed: _guardando ? null : _borrarClave,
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
              const SizedBox(height: 4),
              // --- Estado del catálogo (separado del guardado) ---
              if (_cargandoCatalogo)
                const Row(
                  children: [
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Cargando catálogo…',
                      style: TextStyle(
                        color: AppTheme.darkTextSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                )
              else if (_cantidadCatalogo != null)
                Text(
                  '$_cantidadCatalogo modelos en caché · actualizado '
                  '${_fmtFecha(_fechaCatalogo)}',
                  style: const TextStyle(
                    color: AppTheme.darkTextSecondary,
                    fontSize: 12,
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: AppTheme.accentDanger,
                      fontSize: 12,
                    ),
                  ),
                ),
              // --- Diagnóstico de conexión (DNS/TCP) ---
              Row(
                children: [
                  TextButton.icon(
                    onPressed: _diagnosticando ? null : _probarConexion,
                    icon: _diagnosticando
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_rounded, size: 16),
                    label: Text(
                      _diagnosticando ? 'Probando…' : 'Probar conexión',
                    ),
                  ),
                ],
              ),
              if (_diagnostico != null)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final linea in _diagnostico!)
                        Text(
                          linea,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.darkText,
                            height: 1.45,
                          ),
                        ),
                    ],
                  ),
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
                    onPressed: _cargandoCatalogo
                        ? null
                        : () async {
                            await _precargarCatalogo();
                            if (mounted && _error == null) {
                              _snack('Catálogo actualizado.');
                            }
                          },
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
