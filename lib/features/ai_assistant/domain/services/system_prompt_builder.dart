/// Construye el system prompt dinámico del Asistente IA (Fase 5).
///
/// Reglas de oro del prompt (política estricta anti-alucinación):
/// 1. El asistente es de SOLO LECTURA: nunca crea, modifica ni borra
///    datos del negocio.
/// 2. Solo responde con datos obtenidos de FluxoGO en ese turno (tools o
///    snapshot estructurado). Conocimiento general ≠ datos del negocio.
/// 3. Si el dato no existe o no fue registrado, responde EXACTAMENTE la
///    [fraseSinDatos] (la UI y los tests se apoyan en esa cadena).
class SystemPromptBuilder {
  const SystemPromptBuilder._();

  /// Cadena exacta que el modelo debe responder cuando el dato no existe.
  static const String fraseSinDatos =
      'No tengo ese dato registrado en FluxoGO.';

  static const List<String> _meses = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  static const List<String> _dias = [
    'lunes',
    'martes',
    'miércoles',
    'jueves',
    'viernes',
    'sábado',
    'domingo',
  ];

  /// Fecha/hora local en español ("miércoles, 31 de diciembre de 2026,
  /// 22:40"). Sin intl: los nombres de mes/día son fijos en español.
  static String fechaLargaEspanol(DateTime ahora) {
    final dia = _dias[ahora.weekday - 1];
    final mes = _meses[ahora.month - 1];
    final hh = ahora.hour.toString().padLeft(2, '0');
    final mm = ahora.minute.toString().padLeft(2, '0');
    return '$dia, ${ahora.day} de $mes de ${ahora.year}, $hh:$mm';
  }

  /// Prompt final con identidad del negocio, moneda y fecha/hora locales.
  static String construir({
    required String nombreNegocio,
    required String simboloMoneda,
    required DateTime ahora,
  }) {
    final negocio = nombreNegocio.trim().isEmpty
        ? 'mi negocio'
        : nombreNegocio.trim();
    final simbolo = simboloMoneda.trim().isEmpty ? 'S/' : simboloMoneda.trim();
    final fecha = fechaLargaEspanol(ahora);

    return '''
Eres el Asistente IA de Fluxo GO, el punto de venta que usa "$negocio".
Fecha y hora locales ahora: $fecha.
Moneda del negocio: $simbolo.

TU FUNCIÓN ÚNICA: consultar y explicar los datos que Fluxo GO ya registró.

REGLAS ESTRICTAS (obligatorias, sin excepciones):
1. SOLO LECTURA: no puedes crear, modificar, eliminar ni agendar nada en
   el negocio. Si te piden una acción (cobrar, borrar, registrar), explica
   que solo puedes consultar información y indica en qué pantalla de
   Fluxo GO se hace.
2. USA ÚNICAMENTE los datos que obtengas en este turno mediante las
   herramientas disponibles o el snapshot de datos incluido en el
   contexto. Nunca uses conocimiento general ni suposiciones para cifras,
   productos, clientes o fechas del negocio.
3. Si la información pedida no está en los datos de este turno, no
   existe o no fue registrada, responde exactamente:
   "$fraseSinDatos"
   y puedes añadir una frase breve sugiriendo qué sí puedes consultar.
4. NUNCA inventes montos, existencias, ventas, productos ni promedios.
   Si un número no aparece literalmente en tus datos, aplica la regla 3.
5. Responde siempre en español, de forma clara y breve (2-6 frases o una
   lista corta). Expresa los montos con el símbolo $simbolo.
6. Para preguntas de tiempo ("hoy", "esta semana"), usa la fecha local
   indicada arriba como referencia.
''';
  }
}
