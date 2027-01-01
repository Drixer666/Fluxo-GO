import 'dart:convert';

import 'package:fluxo_go/features/ai_assistant/data/datasources/nim_client.dart';
import 'package:fluxo_go/features/ai_assistant/data/services/ai_assistant_config_service.dart';
import 'package:fluxo_go/features/ai_assistant/data/services/business_data_context_service.dart';
import 'package:fluxo_go/features/ai_assistant/domain/entities/ai_message.dart';

/// Resultado final de un turno del asistente.
class ResultadoChatIa {
  const ResultadoChatIa({
    required this.contenido,
    required this.fuentes,
    required this.modelo,
  });

  final String contenido;

  /// Fuentes usadas: nombres de herramientas consultadas o 'snapshot'.
  final List<String> fuentes;

  final String modelo;
}

/// Orquestador de un turno de chat (Fase 5).
///
/// Dos caminos, decididos por la memoria de soporte de tools por modelo:
/// 1. **Tool calling** (modelo compatible): bucle de hasta
///    [maxIteracionesHerramientas] iteraciones resolviendo cada
///    `tool_call` con [BusinessDataContextService] (solo lectura). En la
///    última iteración ya no se envían herramientas, así el modelo se
///    ve obligado a responder con texto.
/// 2. **Snapshot estructurado** (modelo sin tools o error 400 de
///    herramientas): un JSON condensado del negocio viaja como mensaje de
///    sistema y la respuesta se pide EN STREAMING; si la conexión se
///    cae, hay caída transparente a respuesta completa (un solo
///    `chat`), sin enteros intermedios para el usuario.
class AiChatService {
  AiChatService({
    required this.cliente,
    required this.contexto,
    required this.config,
    required this.systemPrompt,
  });

  final NimClient cliente;
  final BusinessDataContextService contexto;
  final AiAssistantConfigService config;
  final String systemPrompt;

  /// Tope de iteraciones del bucle de herramientas (spec Fase 5).
  static const int maxIteracionesHerramientas = 4;

  /// Cuántos mensajes del historial previo entran en el contexto.
  static const int historialEnContexto = 12;

  /// Ejecuta un turno completo y devuelve la respuesta final.
  ///
  /// [alDelta] recibe trozos de texto SOLO en el camino de streaming
  /// (snapshot); la UI los va appending al mensaje en construcción.
  Future<ResultadoChatIa> responder({
    required String modelo,
    required String pregunta,
    required List<AiMessage> historialPrevio,
    required void Function(String delta) alDelta,
  }) async {
    final soporteTools = await config.toolsSoportadas(modelo);
    if (soporteTools == false) {
      return _responderConSnapshot(
        modelo: modelo,
        pregunta: pregunta,
        historialPrevio: historialPrevio,
        alDelta: alDelta,
      );
    }
    try {
      return await _responderConHerramientas(
        modelo: modelo,
        pregunta: pregunta,
        historialPrevio: historialPrevio,
      );
    } on NimException catch (e) {
      if (e.esHerramientasNoSoportadas) {
        // El modelo no admite tools: se recuerda y se reintenta con
        // snapshot en el mismo turno (caída transparente).
        await config.marcarTools(modelo, soporta: false);
        return _responderConSnapshot(
          modelo: modelo,
          pregunta: pregunta,
          historialPrevio: historialPrevio,
          alDelta: alDelta,
        );
      }
      rethrow;
    }
  }

  // --- Camino 1: tool calling --------------------------------------------

  Future<ResultadoChatIa> _responderConHerramientas({
    required String modelo,
    required String pregunta,
    required List<AiMessage> historialPrevio,
  }) async {
    final mensajes = _mensajesBase(pregunta, historialPrevio);
    final fuentes = <String>[];

    for (
      var iteracion = 1;
      iteracion <= maxIteracionesHerramientas;
      iteracion++
    ) {
      final esUltimaVuelta = iteracion == maxIteracionesHerramientas;
      final resp = await cliente.chat(
        modelo: modelo,
        mensajes: mensajes,
        herramientas: esUltimaVuelta
            ? null
            : BusinessDataContextService.definicionesHerramientas(),
      );
      if (!resp.quiereHerramientas) {
        final contenido = resp.contenido.trim();
        if (contenido.isEmpty) {
          throw const NimException(
            'El modelo devolvió una respuesta vacía. Inténtalo de nuevo.',
          );
        }
        await config.marcarTools(modelo, soporta: true);
        return ResultadoChatIa(
          contenido: contenido,
          fuentes: fuentes,
          modelo: modelo,
        );
      }
      // Se conserva el mensaje del asistente con sus tool_calls (formato
      // OpenAI) y se responde cada llamada con el resultado de la
      // herramienta (solo lectura).
      mensajes.add({
        'role': 'assistant',
        'content': resp.contenido,
        'tool_calls': [
          for (final c in resp.toolCalls)
            {
              'id': c.id,
              'type': 'function',
              'function': {
                'name': c.nombre,
                'arguments': jsonEncode(c.argumentos),
              },
            },
        ],
      });
      for (final c in resp.toolCalls) {
        if (!fuentes.contains(c.nombre)) fuentes.add(c.nombre);
        final resultado = await contexto.ejecutarHerramienta(
          c.nombre,
          c.argumentos,
        );
        mensajes.add({
          'role': 'tool',
          'tool_call_id': c.id,
          'content': jsonEncode(resultado),
        });
      }
    }
    // Inalcanzable en la práctica (la última vuelta fuerza texto); por
    // si acaso, mensaje honesto en español.
    throw const NimException(
      'El modelo agotó las consultas permitidas sin responder. '
      'Vuelve a intentarlo con una pregunta más concreta.',
    );
  }

  // --- Camino 2: snapshot estructurado + streaming ------------------------

  Future<ResultadoChatIa> _responderConSnapshot({
    required String modelo,
    required String pregunta,
    required List<AiMessage> historialPrevio,
    required void Function(String delta) alDelta,
  }) async {
    final snapshot = await contexto.construirSnapshot();
    final mensajes = _mensajesBase(pregunta, historialPrevio);
    mensajes.add({
      'role': 'system',
      'content':
          'SNAPSHOT DE DATOS DE FLUXOGO (única fuente de datos de este '
          'turno; JSON):\n${jsonEncode(snapshot)}',
    });

    // Streaming primero; la caída es transparente (respuesta completa).
    final buffer = StringBuffer();
    try {
      await for (final delta in cliente.chatStream(
        modelo: modelo,
        mensajes: mensajes,
      )) {
        buffer.write(delta);
        alDelta(delta);
      }
      if (buffer.isNotEmpty) {
        final contenido = buffer.toString().trim();
        if (contenido.isNotEmpty) {
          return ResultadoChatIa(
            contenido: contenido,
            fuentes: const ['snapshot'],
            modelo: modelo,
          );
        }
      }
    } on NimException catch (e) {
      // Errores de modelo/clave se propagan (no tienen sentido reintentar
      // con respuesta completa); solo se absuelve la caída de conexión.
      if (!e.esSinConexion) rethrow;
    }
    // Caída transparente: respuesta completa en un solo viaje.
    final resp = await cliente.chat(modelo: modelo, mensajes: mensajes);
    final contenido = resp.contenido.trim();
    if (contenido.isEmpty) {
      throw const NimException(
        'El modelo devolvió una respuesta vacía. Inténtalo de nuevo.',
      );
    }
    return ResultadoChatIa(
      contenido: contenido,
      fuentes: const ['snapshot'],
      modelo: modelo,
    );
  }

  // --- Helpers -------------------------------------------------------------

  /// System prompt + historial reciente (rol/contenido) + la pregunta.
  List<Map<String, dynamic>> _mensajesBase(
    String pregunta,
    List<AiMessage> historialPrevio,
  ) {
    final mensajes = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
    ];
    final recientes = historialPrevio.length > historialEnContexto
        ? historialPrevio.sublist(historialPrevio.length - historialEnContexto)
        : historialPrevio;
    for (final m in recientes) {
      final contenido = m.content.trim();
      if (contenido.isEmpty) continue;
      mensajes.add({
        'role': m.esUsuario ? 'user' : 'assistant',
        'content': contenido,
      });
    }
    mensajes.add({'role': 'user', 'content': pregunta});
    return mensajes;
  }
}
