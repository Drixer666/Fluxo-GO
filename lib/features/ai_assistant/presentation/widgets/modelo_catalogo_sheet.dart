import 'package:material_ui/material_ui.dart';

import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/ai_assistant/data/datasources/nim_client.dart';
import 'package:fluxo_go/features/ai_assistant/data/services/ai_assistant_config_service.dart';
import 'package:fluxo_go/features/ai_assistant/domain/entities/nim_modelo.dart';

/// Hoja con el catálogo de modelos NVIDIA NIM (Fase 5).
///
/// - Caché local en shared_preferences (se muestra al instante).
/// - "Actualizar catálogo" hace `GET /v1/models` y re-guarda la caché.
/// - Buscador/filtro por proveedor o nombre (coincidencia en id, nombre
///   corto, proveedor o display name).
/// - Respaldo: ingreso manual del ID del modelo.
/// - Si el modelo seleccionado no aparece en el último catálogo, se
///   avisa (podría haberse retirado; el 404 en uso también lo indica).
///
/// Devuelve por `Navigator.pop` el id del modelo elegido (o `null` si se
/// cierra sin elegir).
class ModeloCatalogoSheet extends StatefulWidget {
  const ModeloCatalogoSheet({
    super.key,
    required this.config,
    this.modeloActual,
  });

  final AiAssistantConfigService config;
  final String? modeloActual;

  /// Atajo para abrir la hoja y esperar el id elegido.
  static Future<String?> abrir(
    BuildContext context, {
    required AiAssistantConfigService config,
    String? modeloActual,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceDim,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.72,
          child: ModeloCatalogoSheet(
            config: config,
            modeloActual: modeloActual,
          ),
        ),
      ),
    );
  }

  @override
  State<ModeloCatalogoSheet> createState() => _ModeloCatalogoSheetState();
}

class _ModeloCatalogoSheetState extends State<ModeloCatalogoSheet> {
  final _filtroCtrl = TextEditingController();
  final _manualCtrl = TextEditingController();

  List<NimModelo> _modelos = const [];
  DateTime? _fechaCache;
  bool _cargandoCache = true;
  bool _actualizando = false;
  String? _error;
  bool _mostrarManual = false;

  @override
  void initState() {
    super.initState();
    _cargarCache();
  }

  @override
  void dispose() {
    _filtroCtrl.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCache() async {
    try {
      final modelos = await widget.config.catalogoCache().timeout(
        const Duration(seconds: 10),
      );
      final fecha = await widget.config.fechaActualizacionCatalogo().timeout(
        const Duration(seconds: 10),
      );
      if (!mounted) return;
      setState(() {
        _modelos = modelos;
        _fechaCache = fecha;
      });
    } catch (_) {
      // Caché ilegible: se queda vacía; "Actualizar catálogo" rescata.
    } finally {
      if (mounted) setState(() => _cargandoCache = false);
    }
  }

  Future<void> _actualizarCatalogo() async {
    setState(() {
      _actualizando = true;
      _error = null;
    });
    NimClient? cliente;
    try {
      cliente = await widget.config.crearCliente().timeout(
        const Duration(seconds: 15),
      );
      if (cliente == null) {
        if (!mounted) return;
        setState(() {
          _error =
              'No hay clave de API. Guárdala primero en Ajustes → '
              'Asistente IA.';
        });
        return;
      }
      final modelos = await cliente.listarModelos().timeout(
        const Duration(seconds: 40),
      );
      await widget.config
          .guardarCatalogo(modelos)
          .timeout(const Duration(seconds: 15));
      final fecha = await widget.config.fechaActualizacionCatalogo().timeout(
        const Duration(seconds: 10),
      );
      if (!mounted) return;
      setState(() {
        _modelos = modelos;
        _fechaCache = fecha;
      });
    } on NimException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } catch (e) {
      // Timeout o fallo inesperado: error real en español, sin spinner.
      if (mounted) {
        setState(() => _error = 'No se pudo actualizar el catálogo: $e');
      }
    } finally {
      cliente?.cerrar();
      if (mounted) setState(() => _actualizando = false);
    }
  }

  Future<void> _elegir(String id) async {
    await widget.config.guardarModelo(id);
    if (mounted) Navigator.of(context).pop(id);
  }

  String _fmtFecha(DateTime? f) {
    if (f == null) return 'nunca';
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(f.day)}/${dos(f.month)} ${dos(f.hour)}:${dos(f.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final filtro = _filtroCtrl.text.trim().toLowerCase();
    final visibles = filtro.isEmpty
        ? _modelos
        : _modelos.where((m) => m.coincide(filtro)).toList();
    final actual = widget.modeloActual;
    final avisoRetirado =
        actual != null &&
        _modelos.isNotEmpty &&
        !_modelos.any((m) => m.id == actual);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
          child: Row(
            children: [
              const Icon(
                Icons.memory_rounded,
                color: AppTheme.accentCyan,
                size: 22,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Modelos del Asistente IA',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Cerrar',
                icon: const Icon(Icons.close_rounded, color: Colors.white70),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            _cargandoCache
                ? 'Cargando caché…'
                : '${_modelos.length} modelos en caché · actualizado '
                      '${_fmtFecha(_fechaCache)}',
            style: const TextStyle(
              color: AppTheme.darkTextSecondary,
              fontSize: 12,
            ),
          ),
        ),
        if (avisoRetirado)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.accentWarning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.accentWarning),
              ),
              child: const Text(
                'El modelo seleccionado no aparece en el último catálogo: '
                'podría haberse retirado. Elige otro o actualiza el '
                'catálogo.',
                style: TextStyle(color: AppTheme.accentWarning, fontSize: 12),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: TextField(
            controller: _filtroCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Filtrar por nombre o proveedor…',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              isDense: true,
              filled: true,
              fillColor: AppTheme.surfaceContainerHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            style: const TextStyle(color: Colors.white),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Row(
            children: [
              FilledButton.tonalIcon(
                onPressed: _actualizando ? null : _actualizarCatalogo,
                icon: _actualizando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  _actualizando ? 'Actualizando…' : 'Actualizar catálogo',
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () =>
                    setState(() => _mostrarManual = !_mostrarManual),
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('ID manual'),
              ),
            ],
          ),
        ),
        if (_mostrarManual)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _manualCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ID del modelo (ej. meta-llama/…)',
                      isDense: true,
                      filled: true,
                      fillColor: AppTheme.surfaceContainerHigh,
                    ),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    final id = _manualCtrl.text.trim();
                    if (id.isEmpty) return;
                    _elegir(id);
                  },
                  child: const Text('Usar'),
                ),
              ],
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              _error!,
              style: const TextStyle(
                color: AppTheme.accentDanger,
                fontSize: 12,
              ),
            ),
          ),
        const SizedBox(height: 6),
        Expanded(
          child: _modelos.isEmpty && !_actualizando
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Sin catálogo en caché. Configura tu clave y pulsa '
                    '"Actualizar catálogo" para descargar los modelos '
                    'disponibles, o ingresa un ID manualmente.',
                    style: TextStyle(color: AppTheme.darkTextSecondary),
                  ),
                )
              : ListView.builder(
                  itemCount: visibles.length,
                  itemBuilder: (context, i) {
                    final m = visibles[i];
                    final seleccionado = m.id == actual;
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        seleccionado
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: seleccionado
                            ? AppTheme.accentGreen
                            : Colors.white24,
                      ),
                      title: Text(
                        m.nombreCorto,
                        style: TextStyle(
                          color: seleccionado
                              ? AppTheme.accentGreen
                              : Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        '${m.proveedor} · ${m.id}',
                        style: const TextStyle(
                          color: AppTheme.darkTextSecondary,
                          fontSize: 11,
                        ),
                      ),
                      onTap: () => _elegir(m.id),
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
