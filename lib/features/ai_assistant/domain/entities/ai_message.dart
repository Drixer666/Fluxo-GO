import 'dart:convert';

/// Mensaje del historial local del Asistente IA (tabla `ai_messages`).
///
/// Solo se persisten los mensajes de usuario y las respuestas FINALES del
/// asistente; los pasos intermedios de tool-calling son efímeros (viven
/// dentro del turno en el chat service) porque no aportan valor al dueño
/// del negocio y ensuciarían el historial.
class AiMessage {
  const AiMessage({
    this.id,
    required this.role,
    required this.content,
    this.modelo,
    this.fuentes,
    required this.createdAt,
  });

  final int? id;

  /// 'user' | 'assistant'.
  final String role;

  final String content;

  /// Modelo que generó la respuesta (solo en role='assistant').
  final String? modelo;

  /// JSON con la lista de fuentes usadas ('nombre_herramienta' o
  /// 'snapshot'); habilita el "Ver fuente de datos" de la UI.
  final String? fuentes;

  final DateTime createdAt;

  bool get esUsuario => role == 'user';

  /// Lista de fuentes legibles (decodifica [fuentes] con tolerancia: si el
  /// JSON está corrupto devuelve una lista vacía).
  List<String> obtenerFuentes() {
    final crudo = fuentes;
    if (crudo == null || crudo.isEmpty) return const [];
    try {
      final decodificado = jsonDecode(crudo);
      if (decodificado is! List) return const [];
      return decodificado.whereType<String>().toList();
    } catch (_) {
      return const [];
    }
  }
}
