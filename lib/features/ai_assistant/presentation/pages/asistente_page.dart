import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/core/animation/app_background.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/ai_assistant/data/datasources/nim_client.dart';
import 'package:fluxo_go/features/ai_assistant/data/services/ai_chat_service.dart';
import 'package:fluxo_go/features/ai_assistant/domain/entities/ai_message.dart';
import 'package:fluxo_go/features/ai_assistant/presentation/providers/ai_assistant_providers.dart';
import 'package:fluxo_go/features/ai_assistant/presentation/widgets/modelo_catalogo_sheet.dart';
import 'package:go_router/go_router.dart';

/// Chat del Asistente IA (Fase 5) — apartado "Asistente" del shell.
///
/// UI a propósito sobria: historial local (Drift `ai_messages`), badge
/// del modelo activo en cabecera (tocarlo abre el catálogo), chips de
/// preguntas rápidas, streaming con caída transparente (el servicio se
/// encarga), copiar respuesta, "Ver fuente de datos" discreto y limpiar
/// historial. Sin emojis: iconos Material nativos.
class AsistentePage extends ConsumerStatefulWidget {
  const AsistentePage({super.key});

  @override
  ConsumerState<AsistentePage> createState() => _AsistentePageState();
}

class _AsistentePageState extends ConsumerState<AsistentePage> {
  // Preguntas rápidas del spec de rediseño 2027 §7.3.
  static const List<String> _preguntasRapidas = [
    '¿Cómo me fue hoy?',
    '¿Cuánto gano hoy?',
    'Fiados pendientes',
    'Por vencer',
    '¿Qué falta reponer?',
  ];

  static const Map<String, String> _nombresAmigables = {
    'resumen_ventas_hoy': 'Resumen de ventas del día',
    'rentabilidad_dia': 'Rentabilidad del día',
    'buscar_productos': 'Búsqueda de productos',
    'productos_bajo_minimo': 'Productos bajo el mínimo',
    'vencimientos_proximos': 'Vencimientos próximos',
    'ventas_por_dia': 'Ventas por día',
    'productos_mas_vendidos': 'Productos más vendidos',
    'estado_cajas_hoy': 'Estado de cajas del día',
    'snapshot': 'Snapshot estructurado de datos del negocio',
  };

  final _ctrl = TextEditingController();
  final _scroll = ScrollController();

  List<AiMessage> _mensajes = const [];
  bool _cargando = true;
  bool _generando = false;
  String _contenidoEnVivo = '';
  String? _modelo;
  bool _hayClave = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargarEstado();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cargarEstado() async {
    try {
      final config = ref.read(aiAssistantConfigServiceProvider);
      final modelo = await config.modeloSeleccionado();
      final clave = await config.hayClave();
      final mensajes = await ref.read(aiMessagesDatasourceProvider).listar();
      if (!mounted) return;
      setState(() {
        _modelo = modelo;
        _hayClave = clave;
        _mensajes = mensajes;
        _cargando = false;
      });
    } catch (e) {
      // Almacenamiento preferences/secure storage: error visible en vez
      // de spinner infinito.
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'No se pudo cargar la configuración del asistente: $e';
      });
    }
  }

  void _snack(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  // --- Envío de un turno ---------------------------------------------------

  Future<void> _enviar([String? textoDirecto]) async {
    if (_generando) return;
    final texto = (textoDirecto ?? _ctrl.text).trim();
    if (texto.isEmpty) return;

    final config = ref.read(aiAssistantConfigServiceProvider);
    final clave = await config.claveEfectiva();
    if (clave == null) {
      _setStateSeguro(
        () => _error =
            'Primero configura tu clave de NVIDIA NIM en Ajustes → '
            'Asistente IA.',
      );
      return;
    }
    var modelo = await config.modeloSeleccionado();
    if (modelo == null) {
      final elegido = await _abrirSelector();
      if (elegido == null) return;
      modelo = elegido;
    }
    final cliente = await config.crearCliente();
    if (cliente == null) return;

    // El prompt se recalcula por turno para traer fecha/hora frescas.
    ref.invalidate(systemPromptIaProvider);
    final prompt = await ref.read(systemPromptIaProvider.future);

    final datasource = ref.read(aiMessagesDatasourceProvider);
    final mensajeUsuario = await datasource.agregar(
      role: 'user',
      content: texto,
    );
    final historialPrevio = _mensajes;

    _setStateSeguro(() {
      _mensajes = [..._mensajes, mensajeUsuario];
      _generando = true;
      _contenidoEnVivo = '';
      _error = null;
      _ctrl.clear();
    });
    _irAlFinal();

    try {
      final servicio = AiChatService(
        cliente: cliente,
        contexto: ref.read(businessDataContextProvider),
        config: config,
        systemPrompt: prompt,
      );
      final resultado = await servicio.responder(
        modelo: modelo,
        pregunta: texto,
        historialPrevio: historialPrevio,
        alDelta: (delta) {
          _setStateSeguro(() => _contenidoEnVivo += delta);
          _irAlFinal();
        },
      );
      final guardado = await datasource.agregar(
        role: 'assistant',
        content: resultado.contenido,
        modelo: resultado.modelo,
        fuentes: jsonEncode(resultado.fuentes),
      );
      _setStateSeguro(() {
        _mensajes = [..._mensajes, guardado];
        _generando = false;
        _contenidoEnVivo = '';
      });
      _irAlFinal();
    } on NimException catch (e) {
      await _fallar(e.mensaje, modeloInexistente: e.esModeloInexistente);
    } catch (e) {
      await _fallar('No se pudo completar la consulta: $e');
    } finally {
      cliente.cerrar();
    }
  }

  Future<void> _fallar(String mensaje, {bool modeloInexistente = false}) async {
    _setStateSeguro(() {
      _generando = false;
      _contenidoEnVivo = '';
      _error = mensaje;
    });
    if (modeloInexistente) {
      final elegido = await _abrirSelector();
      if (elegido != null) {
        _setStateSeguro(() {
          _modelo = elegido;
          _error = null;
        });
      }
    }
  }

  /// setState protegido contra desmontaje (los callbacks asíncronos del
  /// servicio pueden resolver después de salir de la pantalla).
  void _setStateSeguro(VoidCallback accion) {
    if (!mounted) return;
    setState(accion);
  }

  // --- Acciones de cabecera / mensajes --------------------------------------

  Future<String?> _abrirSelector() {
    final config = ref.read(aiAssistantConfigServiceProvider);
    return ModeloCatalogoSheet.abrir(
      context,
      config: config,
      modeloActual: _modelo,
    );
  }

  Future<void> _limpiarHistorial() async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Limpiar el historial?'),
        content: const Text(
          'Se borrarán todas las conversaciones guardadas en este '
          'dispositivo. Tus ventas, productos y demás datos del negocio '
          'no se ven afectados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Limpiar'),
          ),
        ],
      ),
    );
    if (confirmado != true) return;
    await ref.read(aiMessagesDatasourceProvider).limpiar();
    _setStateSeguro(() => _mensajes = const []);
    _snack('Historial limpiado.');
  }

  Future<void> _copiar(AiMessage mensaje) async {
    await Clipboard.setData(ClipboardData(text: mensaje.content));
    _snack('Respuesta copiada.');
  }

  void _verFuentes(AiMessage mensaje) {
    final fuentes = mensaje.obtenerFuentes();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceDim,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.data_object_rounded,
                  color: AppTheme.accentCyan,
                  size: 20,
                ),
                SizedBox(width: 8),
                Text(
                  'Fuente de datos',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (fuentes.isEmpty)
              const Text(
                'Esta respuesta no consultó datos registrados (fue '
                'general).',
                style: TextStyle(color: AppTheme.darkTextSecondary),
              )
            else
              for (final f in fuentes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Icon(
                          Icons.check_circle_rounded,
                          size: 14,
                          color: AppTheme.accentGreen,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _nombresAmigables[f] ?? f,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
            const SizedBox(height: 8),
            Text(
              'Modelo: ${mensaje.modelo ?? '—'}',
              style: const TextStyle(
                color: AppTheme.darkTextSecondary,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      ),
    );
  }

  void _irAlFinal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  static String _nombreCorto(String id) {
    final idx = id.lastIndexOf('/');
    return idx >= 0 && idx < id.length - 1 ? id.substring(idx + 1) : id;
  }

  // --- Construcción ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    // FIX 01-ene-2027: esta pantalla se construye con el arranque del
    // shell (todas las ramas vivas) y su estado se cargaba una sola
    // vez; al guardar la clave en Ajustes quedaba "bloqueada" pidiendo
    // una clave ya guardada. Escucha el contador de configuración y
    // recarga (clave/modelo/historial) sin recrearse.
    ref.listen<int>(configIaVersionProvider, (_, __) => _cargarEstado());
    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: Column(
              children: [
                _cabecera(),
                Expanded(child: _cuerpo()),
                _zonaEntrada(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Header (rediseño 2027 §7.1): ícono robot coral + "Asistente"
  /// 22 w700 + "Datos en tiempo real" 12; a la derecha, chip pill del
  /// modelo activo (fondo coral suave, texto coral truncado, tap abre
  /// el catálogo) y papelera sutil.
  Widget _cabecera() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
      child: Row(
        children: [
          const Icon(Icons.smart_toy_rounded, color: AppTheme.coral, size: 26),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Asistente',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Datos en tiempo real',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          _badgeModelo(),
          IconButton(
            tooltip: 'Limpiar historial',
            onPressed: (_mensajes.isEmpty || _generando)
                ? null
                : _limpiarHistorial,
            icon: const Icon(
              Icons.delete_sweep_rounded,
              color: AppTheme.textMuted,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  /// Chip pill del modelo activo (rediseño 2027 §7.1): fondo
  /// `coralBgSoft`, borde `coralBorderSoft`, texto coral truncado.
  /// Sin modelo: danger suave. Tap abre el selector de catálogo.
  Widget _badgeModelo() {
    final sinModelo = _modelo == null;
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: InkWell(
        onTap: _abrirSelector,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: sinModelo ? AppTheme.dangerBgSoft : AppTheme.coralBgSoft,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: sinModelo
                  ? AppTheme.borderDanger
                  : AppTheme.coralBorderSoft,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.memory_rounded,
                size: 14,
                color: sinModelo ? AppTheme.dangerText : AppTheme.coral,
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  sinModelo ? 'Sin modelo' : _nombreCorto(_modelo!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: sinModelo ? AppTheme.dangerText : AppTheme.coral,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cuerpo() {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_mensajes.isEmpty && !_generando) {
      return _estadoVacio();
    }
    final total = _mensajes.length + (_generando ? 1 : 0);
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      itemCount: total,
      itemBuilder: (context, i) {
        if (i < _mensajes.length) return _burbuja(_mensajes[i]);
        return _burbujaEnVivo();
      },
    );
  }

  Widget _estadoVacio() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_outline_rounded,
              size: 52,
              color: AppTheme.darkTextSecondary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 14),
            const Text(
              'Pregúntale a tu negocio',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Ventas de hoy, ganancia, stock, vencimientos y más. Solo '
              'lee datos: nunca modifica tu negocio. Si algo no está '
              'registrado, te lo dirá con honestidad.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.darkTextSecondary, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  /// Burbujas con contraste claro (rediseño 2027 §7.2): usuario a la
  /// derecha (máx. 78%, fondo coral suave, borde coral, radio 18 con
  /// esquina inferior derecha 6); IA a la izquierda (máx. 88%, fondo
  /// surfaceCard, borde sutil, radio 18 con esquina inferior izquierda
  /// 6) y pie discreto con divisor: fuente de datos + copiar.
  Widget _burbuja(AiMessage m) {
    final esUsuario = m.esUsuario;
    final maxAncho =
        MediaQuery.of(context).size.width * (esUsuario ? 0.78 : 0.88);
    return Align(
      alignment: esUsuario ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: BoxConstraints(maxWidth: maxAncho),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: esUsuario ? AppTheme.coralBgSoft : AppTheme.surfaceCard,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(esUsuario ? 18 : 6),
            bottomRight: Radius.circular(esUsuario ? 6 : 18),
          ),
          border: Border.all(
            color: esUsuario ? AppTheme.coralBorderSoft : AppTheme.borderSubtle,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              m.content,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 14.5,
                height: 1.35,
              ),
            ),
            if (!esUsuario) ...[
              const SizedBox(height: 8),
              Container(height: 1, color: AppTheme.borderSubtle),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.description_outlined,
                    size: 14,
                    color: AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: TextButton(
                      onPressed: () => _verFuentes(m),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        textStyle: const TextStyle(fontSize: 12),
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 26),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        alignment: Alignment.centerLeft,
                      ),
                      child: const Text('Ver fuente de datos'),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    tooltip: 'Copiar',
                    onPressed: () => _copiar(m),
                    icon: const Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: AppTheme.textSecondary,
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

  Widget _burbujaEnVivo() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.88,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(18),
          ),
          border: Border.all(color: AppTheme.borderSubtle),
        ),
        child: _contenidoEnVivo.isEmpty
            ? const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Consultando datos de tu negocio…',
                    style: TextStyle(
                      color: AppTheme.darkTextSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              )
            : SelectableText(
                _contenidoEnVivo,
                style: const TextStyle(color: AppTheme.darkText, height: 1.35),
              ),
      ),
    );
  }

  Widget _zonaEntrada() {
    if (!_hayClave) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderCyan),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.key_off_rounded,
                    color: AppTheme.accentWarning,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'El Asistente IA necesita una clave de NVIDIA NIM',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Guárdala en Ajustes → Asistente IA. La clave queda solo '
                'en este dispositivo.',
                style: TextStyle(
                  color: AppTheme.darkTextSecondary,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => context.go('/ajustes'),
                icon: const Icon(Icons.settings_rounded, size: 18),
                label: const Text('Configurar en Ajustes'),
              ),
              // Respaldo por si el estado quedó obsoleto (la clave se
              // guardó en otra sesión de la app): relee sin reiniciar.
              TextButton.icon(
                onPressed: _cargarEstado,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Ya la guardé — reintentar'),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
              decoration: BoxDecoration(
                color: AppTheme.accentDanger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.accentDanger),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppTheme.accentDanger,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: AppTheme.accentDanger,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    onPressed: () => _setStateSeguro(() => _error = null),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppTheme.accentDanger,
                    ),
                  ),
                ],
              ),
            ),
          ),
        // Chips de preguntas rápidas (rediseño 2027 §7.3): fila
        // desplazable justo encima del input.
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            children: [
              for (final pregunta in _preguntasRapidas)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    label: Text(pregunta),
                    backgroundColor: AppTheme.surfaceInput,
                    side: const BorderSide(color: AppTheme.borderSubtle),
                    labelStyle: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 12,
                    ),
                    onPressed: _generando ? null : () => _enviar(pregunta),
                  ),
                ),
            ],
          ),
        ),
        // Compositor inferior (§7.4): input surfaceInput + borde sutil
        // (radio 16) y botón cuadrado 46×46 (radio 14) en menta con el
        // avión de papel oscuro.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  enabled: !_generando,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _enviar(),
                  decoration: InputDecoration(
                    hintText: 'Pregunta por tus ventas, stock, caja...',
                    hintStyle: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: AppTheme.surfaceInput,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: AppTheme.borderSubtle,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: AppTheme.borderSubtle,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: AppTheme.mint,
                        width: 1.5,
                      ),
                    ),
                  ),
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _generando ? null : () => _enviar(),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(46, 46),
                  maximumSize: const Size(46, 46),
                  padding: EdgeInsets.zero,
                  backgroundColor: AppTheme.mint,
                  foregroundColor: AppTheme.textOnAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _generando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.textOnAccent,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 20),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
