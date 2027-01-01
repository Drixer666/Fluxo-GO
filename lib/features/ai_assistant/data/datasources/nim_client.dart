import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'package:fluxo_go/features/ai_assistant/domain/entities/nim_modelo.dart';

/// Error del cliente NIM con mensaje claro en español para la UI.
///
/// Las banderas permiten a [AiChatService] reaccionar sin parsear texto:
/// [esHerramientasNoSoportadas] dispara el fallback a snapshot y
/// [esModeloInexistente] pide elegir otro modelo en el catálogo.
class NimException implements Exception {
  const NimException(
    this.mensaje, {
    this.statusCode,
    this.esModeloInexistente = false,
    this.esHerramientasNoSoportadas = false,
    this.esSinConexion = false,
    this.esFalloDns = false,
  });

  final String mensaje;
  final int? statusCode;

  /// 404: el modelo guardado ya no existe en el catálogo.
  final bool esModeloInexistente;

  /// 400 relacionado con `tools`: el modelo no soporta tool calling.
  final bool esHerramientasNoSoportadas;

  /// Sin red, DNS caído o timeout.
  final bool esSinConexion;

  /// El fallo fue de resolución DNS del dispositivo (`Failed host
  /// lookup` / EAI_NODATA): el cliente reintenta automáticamente con
  /// DNS independiente (DoH 8.8.8.8 → UDP 1.1.1.1/8.8.8.8).
  final bool esFalloDns;

  @override
  String toString() => mensaje;
}

/// Una llamada a herramienta devuelta por el modelo.
class NimToolCall {
  const NimToolCall({
    required this.id,
    required this.nombre,
    required this.argumentos,
  });

  final String id;
  final String nombre;
  final Map<String, dynamic> argumentos;
}

/// Respuesta final (sin tool calls) de `chat/completions`.
class NimRespuesta {
  const NimRespuesta({required this.contenido, this.toolCalls = const []});

  final String contenido;
  final List<NimToolCall> toolCalls;

  bool get quiereHerramientas => toolCalls.isNotEmpty;
}

/// Cliente del API de NVIDIA NIM (compatible con OpenAI).
///
/// Base por defecto `https://integrate.api.nvidia.com/v1`, sobreescribible
/// con `--dart-define=NVIDIA_NIM_BASE_URL=...`. La clave NUNCA se
/// hardcodea: llega por constructor (ver
/// [AiAssistantConfigService.crearCliente], que la toma de
/// `--dart-define=NVIDIA_NIM_API_KEY` o del almacenamiento seguro).
class NimClient {
  NimClient({required this.apiKey, String? baseUrl})
    : _baseUrl = NimClient.resolverBaseUrl(baseUrl);

  static const String baseUrlPorDefecto = 'https://integrate.api.nvidia.com/v1';

  /// Override opcional de compilación (proxies, endpoints propios).
  static const String baseUrlDefinido = String.fromEnvironment(
    'NVIDIA_NIM_BASE_URL',
  );

  /// Sanea la base: trim y sin barra final (las URLs se construyen como
  /// `$_baseUrl/models`; evita dobles slashes o `/v1/v1` si el define
  /// venía con `/`). Vacía → [baseUrlPorDefecto].
  static String resolverBaseUrl(String? baseUrl) {
    final candidata = (baseUrl != null && baseUrl.isNotEmpty)
        ? baseUrl
        : baseUrlDefinido;
    final limpia = candidata.trim();
    if (limpia.isEmpty) return baseUrlPorDefecto;
    return limpia.endsWith('/')
        ? limpia.substring(0, limpia.length - 1)
        : limpia;
  }

  /// Detalle técnico breve de un fallo (tipo de excepción + primeros
  /// caracteres): la UI lo muestra para identificar al instante si es
  /// red, TLS, DNS o formato de respuesta — sin ocultar la causa real.
  static String detalleTecnico(Object e) {
    final texto = e.toString().replaceAll('\n', ' ').trim();
    final corto = texto.length <= 140 ? texto : '${texto.substring(0, 140)}…';
    return '${e.runtimeType}: $corto';
  }

  /// Extracto del cuerpo HTTP (primera línea truncada a 160 chars) para
  /// acompañar los errores con status (el API de NIM dice el motivo).
  static String extractoCuerpo(String cuerpo) {
    final unaLinea = cuerpo.replaceAll('\n', ' ').trim();
    if (unaLinea.isEmpty) return '';
    return unaLinea.length <= 160 ? unaLinea : '${unaLinea.substring(0, 160)}…';
  }

  // =========================================================================
  // Fallback de DNS independiente (fix `Failed host lookup` en el
  // dispositivo): algunos DNS del teléfono (DNS privado/DoT, filtrado
  // del router o del ISP) responden EAI_NODATA para dominios válidos
  // —verificado en campo: el mismo router resolvía el host para otro
  // dispositivo—. Cuando el DNS del sistema falla, se resuelve el host
  // por rutas independientes y se conecta a la IP conservando TLS
  // contra el hostname ORIGINAL (SNI + verificación de certificado
  // intactos; solo se evita el DNS roto).
  // =========================================================================

  /// ¿El error es de resolución DNS del dispositivo? (SocketException
  /// con 'Failed host lookup' / EAI_NODATA / variantes de plataforma).
  static bool esFalloDns(Object e) {
    if (e is! SocketException) return false;
    final texto = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
    return texto.contains('failed host lookup') ||
        texto.contains('no address associated') ||
        texto.contains('nodename nor servname') ||
        texto.contains('name or service not known') ||
        texto.contains('temporary failure in name resolution');
  }

  /// Resuelve [host] sin depender del DNS del dispositivo:
  /// 1. DNS-over-HTTPS (Google) en la IP literal 8.8.8.8 — sin
  ///    bootstrap de DNS y con certificado válido (verificado).
  /// 2. DNS UDP plano (RFC 1035, consulta A) a 1.1.1.1 y 8.8.8.8.
  /// Devuelve la primera IPv4 hallada o `null` si todas fallan.
  static Future<String?> resolverIndependiente(String host) async {
    final doh = await _dohResolver(host);
    if (doh != null) return doh;
    for (final servidor in const ['1.1.1.1', '8.8.8.8']) {
      final ip = await _dnsUdpPregunta(servidor, host);
      if (ip != null) return ip;
    }
    return null;
  }

  static Future<String?> _dohResolver(String host) async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8);
      try {
        final uri = Uri.https('8.8.8.8', '/resolve', {
          'name': host,
          'type': '1',
        });
        final req = await client.openUrl('GET', uri);
        final resp = await req.close().timeout(const Duration(seconds: 8));
        if (resp.statusCode != 200) return null;
        final cuerpo = await resp
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 8));
        final decod = jsonDecode(cuerpo);
        if (decod is! Map<String, dynamic>) return null;
        final answer = decod['Answer'];
        if (answer is! List) return null;
        for (final item in answer) {
          if (item is Map<String, dynamic> && item['type'] == 1) {
            final data = item['data'];
            if (data is String && data.trim().isNotEmpty) {
              return data.trim();
            }
          }
        }
        return null;
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _dnsUdpPregunta(String servidor, String host) async {
    final RawDatagramSocket socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    } catch (_) {
      return null;
    }
    try {
      final tid = Random.secure().nextInt(0xFFFF);
      socket.send(_dnsConsultaA(tid, host), InternetAddress(servidor), 53);
      final resultado = Completer<String?>();
      final sub = socket.listen((evento) {
        if (resultado.isCompleted) return;
        if (evento == RawSocketEvent.read) {
          final dg = socket.receive();
          if (dg != null) resultado.complete(parsearRespuestaA(dg.data));
        } else if (evento == RawSocketEvent.readClosed ||
            evento == RawSocketEvent.closed ||
            evento == RawSocketEvent.error) {
          resultado.complete(null);
        }
      });
      try {
        return await resultado.future.timeout(const Duration(seconds: 5));
      } finally {
        await sub.cancel();
      }
    } catch (_) {
      return null;
    } finally {
      try {
        socket.close();
      } catch (_) {
        // El socket ya estaba cerrado: sin consecuencias.
      }
    }
  }

  /// Consulta DNS A mínima (RFC 1035): cabecera + pregunta.
  static List<int> _dnsConsultaA(int tid, String host) {
    final nombre = <int>[];
    for (final parte in host.split('.')) {
      nombre.add(parte.length);
      nombre.addAll(parte.codeUnits);
    }
    nombre.add(0);
    return [
      (tid >> 8) & 0xFF,
      tid & 0xFF,
      0x01,
      0x00, // flags: consulta estándar con recursión deseada
      0x00,
      0x01, // QDCOUNT = 1
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
      ...nombre,
      0x00,
      0x01, // QTYPE = A
      0x00,
      0x01, // QCLASS = IN
    ];
  }

  /// Extrae la primera dirección A de una respuesta DNS; `null` si no
  /// hay. Pura y testeable (maneja nombres con puntero de compresión).
  static String? parsearRespuestaA(Uint8List datos) {
    if (datos.length < 12) return null;
    var offset = 12;
    // Saltar el nombre de la pregunta (etiquetas o puntero).
    while (offset < datos.length) {
      final l = datos[offset];
      if (l == 0) {
        offset += 1;
        break;
      }
      if (l & 0xC0 == 0xC0) {
        offset += 2;
        break;
      }
      offset += 1 + l;
    }
    if (offset + 4 > datos.length) return null;
    offset += 4; // qtype + qclass
    final ancount = (datos[6] << 8) | datos[7];
    for (var i = 0; i < ancount && offset < datos.length; i++) {
      final l = datos[offset];
      if (l & 0xC0 == 0xC0) {
        offset += 2; // puntero de compresión
      } else {
        while (offset < datos.length && datos[offset] != 0) {
          offset += 1 + datos[offset];
        }
        offset += 1;
      }
      if (offset + 10 > datos.length) break;
      final tipo = (datos[offset] << 8) | datos[offset + 1];
      final rdLength = (datos[offset + 8] << 8) | datos[offset + 9];
      offset += 10;
      if (tipo == 1 && rdLength == 4 && offset + 4 <= datos.length) {
        return '${datos[offset]}.${datos[offset + 1]}.${datos[offset + 2]}'
            '.${datos[offset + 3]}';
      }
      offset += rdLength;
    }
    return null;
  }

  /// Cliente HTTP que resuelve vía DNS independiente cuando el DNS del
  /// dispositivo falla. La [HttpClient.connectionFactory] entrega el
  /// socket TCP a la IP resuelta, pero el TLS se establece aquí contra
  /// el hostname ORIGINAL (dart:io usa el socket de la factory tal cual
  /// —verificado en http_impl.dart—): SNI y verificación de certificado
  /// intactos, seguridad idéntica a la ruta normal.
  http.Client _clienteConDnsIndependiente() {
    final inner = HttpClient();
    inner.connectionFactory = (url, _, __) async {
      final host = url.host;
      final puerto = url.port;
      final ip = await resolverIndependiente(host);
      if (ip == null) {
        throw SocketException(
          'Failed host lookup: $host '
          '(el DNS independiente también falló)',
        );
      }
      final plano = await Socket.connect(
        ip,
        puerto,
        timeout: const Duration(seconds: 15),
      );
      final seguro = await SecureSocket.secure(
        plano,
        host: host,
      ).timeout(const Duration(seconds: 15));
      return ConnectionTask.fromSocket(Future.value(seguro), () {});
    };
    return IOClient(inner);
  }

  final String apiKey;
  final String _baseUrl;
  final http.Client _http = http.Client();

  /// Cierra el cliente HTTP subyacente.
  void cerrar() => _http.close();

  Map<String, String> get _headers => {
    'Authorization': 'Bearer $apiKey',
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  /// Catálogo de modelos (`GET /v1/models`), ordenado por id.
  ///
  /// Si el DNS del dispositivo falla (EAI_NODATA por DNS privado o
  /// filtrado), reintenta automáticamente con DNS independiente.
  Future<List<NimModelo>> listarModelos() async {
    try {
      return await _listarModelos(_http);
    } on NimException catch (e) {
      if (!e.esFalloDns) rethrow;
      final cliente = _clienteConDnsIndependiente();
      try {
        return await _listarModelos(cliente);
      } finally {
        cliente.close(force: true);
      }
    }
  }

  Future<List<NimModelo>> _listarModelos(http.Client cliente) async {
    http.Response resp;
    try {
      resp = await cliente
          .get(Uri.parse('$_baseUrl/models'), headers: _headers)
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const NimException(
        'NVIDIA NIM no respondió a tiempo (30 s) al pedir el catálogo. '
        'Revisa tu conexión.',
        esSinConexion: true,
      );
    } catch (e) {
      throw NimException(
        'No se pudo contactar a NVIDIA NIM '
        '(${detalleTecnico(e)}). Revisa tu red e inténtalo de nuevo.',
        esSinConexion: true,
        esFalloDns: esFalloDns(e),
      );
    }
    if (resp.statusCode != 200) {
      throw _errorHttp(resp.statusCode, resp.body);
    }
    final dynamic decodificado;
    try {
      decodificado = jsonDecode(utf8.decode(resp.bodyBytes));
    } catch (e) {
      throw NimException(
        'La respuesta del catálogo llegó corrupta '
        '(${extractoCuerpo(resp.body)}).',
      );
    }
    final data = decodificado is Map<String, dynamic>
        ? decodificado['data']
        : null;
    if (data is! List) return const [];
    final modelos = <NimModelo>[];
    for (final item in data) {
      if (item is Map<String, dynamic>) {
        final modelo = NimModelo.fromJson(item);
        if (modelo.id.isNotEmpty) modelos.add(modelo);
      }
    }
    modelos.sort((a, b) => a.id.compareTo(b.id));
    return modelos;
  }

  /// Chat completo (no streaming). [herramientas] activan el tool calling.
  /// Reintenta con DNS independiente si el DNS del dispositivo falla.
  Future<NimRespuesta> chat({
    required String modelo,
    required List<Map<String, dynamic>> mensajes,
    List<Map<String, dynamic>>? herramientas,
    double temperatura = 0.2,
    int maxTokens = 1024,
  }) async {
    try {
      return await _chat(
        cliente: _http,
        modelo: modelo,
        mensajes: mensajes,
        herramientas: herramientas,
        temperatura: temperatura,
        maxTokens: maxTokens,
      );
    } on NimException catch (e) {
      if (!e.esFalloDns) rethrow;
      final cliente = _clienteConDnsIndependiente();
      try {
        return await _chat(
          cliente: cliente,
          modelo: modelo,
          mensajes: mensajes,
          herramientas: herramientas,
          temperatura: temperatura,
          maxTokens: maxTokens,
        );
      } finally {
        cliente.close(force: true);
      }
    }
  }

  Future<NimRespuesta> _chat({
    required http.Client cliente,
    required String modelo,
    required List<Map<String, dynamic>> mensajes,
    List<Map<String, dynamic>>? herramientas,
    required double temperatura,
    required int maxTokens,
  }) async {
    final cuerpo = <String, dynamic>{
      'model': modelo,
      'messages': mensajes,
      'temperature': temperatura,
      'max_tokens': maxTokens,
      'stream': false,
    };
    if (herramientas != null && herramientas.isNotEmpty) {
      cuerpo['tools'] = herramientas;
      cuerpo['tool_choice'] = 'auto';
    }
    http.Response resp;
    try {
      resp = await cliente
          .post(
            Uri.parse('$_baseUrl/chat/completions'),
            headers: _headers,
            body: jsonEncode(cuerpo),
          )
          .timeout(const Duration(seconds: 90));
    } on TimeoutException {
      throw const NimException(
        'El modelo tardó demasiado en responder (90 s). Inténtalo de '
        'nuevo.',
        esSinConexion: true,
      );
    } catch (e) {
      throw NimException(
        'No se pudo contactar a NVIDIA NIM '
        '(${detalleTecnico(e)}). Revisa tu red e inténtalo de nuevo.',
        esSinConexion: true,
        esFalloDns: esFalloDns(e),
      );
    }
    if (resp.statusCode != 200) {
      throw _errorHttp(resp.statusCode, resp.body);
    }
    final dynamic decodificado;
    try {
      decodificado = jsonDecode(utf8.decode(resp.bodyBytes));
    } catch (e) {
      throw NimException(
        'La respuesta del modelo llegó corrupta '
        '(${extractoCuerpo(resp.body)}).',
      );
    }
    return _parsearMensaje(decodificado);
  }

  /// Chat con streaming (SSE): emite deltas de contenido. Si la conexión
  /// falla, el stream lanza [NimException] y el llamador decide la caída
  /// transparente a respuesta completa.
  /// Reintenta con DNS independiente si el DNS del dispositivo falla.
  Stream<String> chatStream({
    required String modelo,
    required List<Map<String, dynamic>> mensajes,
    double temperatura = 0.2,
    int maxTokens = 1024,
  }) {
    http.Request construir() =>
        http.Request('POST', Uri.parse('$_baseUrl/chat/completions'))
          ..headers.addAll(_headers)
          ..body = jsonEncode({
            'model': modelo,
            'messages': mensajes,
            'temperature': temperatura,
            'max_tokens': maxTokens,
            'stream': true,
          });
    return _streamConFallbackDns(construir);
  }

  /// Primer intento con DNS del sistema; si falla por DNS, segundo
  /// intento con [resolverIndependiente] (mismo TLS contra el host
  /// original).
  Stream<String> _streamConFallbackDns(
    http.Request Function() construir,
  ) async* {
    try {
      yield* _streamDeltas(construir(), _http);
      return;
    } on NimException catch (e) {
      if (!e.esFalloDns) rethrow;
    }
    final cliente = _clienteConDnsIndependiente();
    try {
      yield* _streamDeltas(construir(), cliente);
    } finally {
      cliente.close(force: true);
    }
  }

  Stream<String> _streamDeltas(
    http.Request request,
    http.Client cliente,
  ) async* {
    http.StreamedResponse respuesta;
    try {
      respuesta = await cliente
          .send(request)
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const NimException(
        'NVIDIA NIM no respondió a tiempo (30 s) al abrir el stream. '
        'Revisa tu conexión.',
        esSinConexion: true,
      );
    } catch (e) {
      throw NimException(
        'No se pudo contactar a NVIDIA NIM '
        '(${detalleTecnico(e)}). Revisa tu red e inténtalo de nuevo.',
        esSinConexion: true,
        esFalloDns: esFalloDns(e),
      );
    }
    if (respuesta.statusCode != 200) {
      final cuerpo = await respuesta.stream.bytesToString();
      throw _errorHttp(respuesta.statusCode, cuerpo);
    }
    final lineas = respuesta.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    try {
      await for (final linea in lineas.timeout(const Duration(seconds: 60))) {
        if (esLineaFin(linea)) return;
        final delta = deltaDeLineaSse(linea);
        if (delta != null && delta.isNotEmpty) yield delta;
      }
    } on TimeoutException {
      throw const NimException(
        'La respuesta se interrumpió a mitad. Inténtalo de nuevo.',
        esSinConexion: true,
      );
    }
  }

  /// `true` si la línea SSE marca el fin (`data: [DONE]`).
  static bool esLineaFin(String linea) {
    final l = linea.trim();
    if (!l.startsWith('data:')) return false;
    return l.substring(5).trim() == '[DONE]';
  }

  /// Delta de contenido de una línea SSE (`data: {json}`); `null` si la
  /// línea no es data o no trae delta de contenido. Pura y testeable.
  static String? deltaDeLineaSse(String linea) {
    final l = linea.trim();
    if (!l.startsWith('data:')) return null;
    final payload = l.substring(5).trim();
    if (payload.isEmpty || payload == '[DONE]') return null;
    try {
      final decod = jsonDecode(payload);
      if (decod is! Map<String, dynamic>) return null;
      final choices = decod['choices'];
      if (choices is! List || choices.isEmpty) return null;
      final primero = choices.first;
      if (primero is! Map<String, dynamic>) return null;
      final delta = primero['delta'];
      if (delta is! Map<String, dynamic>) return null;
      final contenido = delta['content'];
      return contenido is String ? contenido : null;
    } catch (_) {
      return null;
    }
  }

  NimRespuesta _parsearMensaje(dynamic decodificado) {
    if (decodificado is! Map<String, dynamic>) {
      throw const NimException('La respuesta del modelo llegó corrupta.');
    }
    final choices = decodificado['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const NimException(
        'El servicio devolvió una respuesta vacía. Inténtalo de nuevo.',
      );
    }
    final message = (choices.first as Map<String, dynamic>)['message'];
    if (message is! Map<String, dynamic>) {
      throw const NimException('La respuesta del modelo llegó corrupta.');
    }
    final contenido = (message['content'] as String?) ?? '';
    final calls = <NimToolCall>[];
    final toolCalls = message['tool_calls'];
    if (toolCalls is List) {
      for (final item in toolCalls) {
        if (item is! Map<String, dynamic>) continue;
        final fn = item['function'];
        if (fn is! Map<String, dynamic>) continue;
        final nombre = (fn['name'] as String?)?.trim() ?? '';
        if (nombre.isEmpty) continue;
        calls.add(
          NimToolCall(
            id: (item['id'] as String?)?.trim() ?? '',
            nombre: nombre,
            argumentos: _argumentosDe(fn['arguments']),
          ),
        );
      }
    }
    return NimRespuesta(contenido: contenido, toolCalls: calls);
  }

  static Map<String, dynamic> _argumentosDe(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is String && raw.isNotEmpty) {
      try {
        final decod = jsonDecode(raw);
        if (decod is Map<String, dynamic>) return decod;
      } catch (_) {
        return <String, dynamic>{};
      }
    }
    return <String, dynamic>{};
  }

  /// Errores HTTP del API: mensaje en español + detalle técnico breve
  /// (`[HTTP status: extracto del cuerpo]`) para diagnosticar al instante
  /// (clave inválida, modelo retirado, cuota, formato…).
  NimException _errorHttp(int status, String cuerpo) {
    final bajo = cuerpo.toLowerCase();
    final extracto = extractoCuerpo(cuerpo);
    final sufijo = extracto.isEmpty
        ? '[HTTP $status]'
        : '[HTTP $status: $extracto]';
    switch (status) {
      case 400:
        if (bajo.contains('tool')) {
          return NimException(
            'El modelo elegido no admite herramientas. Usa el modo de '
            'datos directo. $sufijo',
            statusCode: 400,
            esHerramientasNoSoportadas: true,
          );
        }
        return NimException(
          'La solicitud fue rechazada por el servicio. $sufijo',
          statusCode: 400,
        );
      case 401:
      case 403:
        return NimException(
          'La clave de API de NVIDIA NIM no es válida o no tiene permisos. '
          'Revísala en Ajustes → Asistente IA. $sufijo',
          statusCode: 401,
        );
      case 404:
        return NimException(
          'El modelo guardado ya no existe. Abre el catálogo y elige otro '
          'modelo. $sufijo',
          statusCode: 404,
          esModeloInexistente: true,
        );
      case 429:
        return NimException(
          'Demasiadas solicitudes al servicio. Espera un momento y vuelve '
          'a intentar. $sufijo',
          statusCode: 429,
        );
      default:
        if (status >= 500) {
          return NimException(
            'NVIDIA NIM no está disponible en este momento. Inténtalo más '
            'tarde. $sufijo',
            statusCode: status,
          );
        }
        return NimException(
          'El servicio respondió con un error inesperado. $sufijo',
          statusCode: status,
        );
    }
  }
}
