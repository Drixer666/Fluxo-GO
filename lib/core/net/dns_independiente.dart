import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Resolución DNS independiente del teléfono (fix probado en campo:
/// algunos dispositivos/resolvers responden EAI_NODATA para dominios
/// válidos — DNS privado/DoT, filtrado del router o del ISP).
///
/// Rutas en orden:
/// 1. **DNS-over-HTTPS** (Google) en la IP literal 8.8.8.8 — sin
///    bootstrap de DNS y con certificado válido (verificado).
/// 2. **DNS UDP plano** (RFC 1035, consulta A) a 1.1.1.1 y 8.8.8.8.
///
/// Lo usan el cliente NIM (asistente IA) y el cliente HTTP de Supabase
/// (OTP/sync/storage): la conexión TCP va a la IP resuelta, pero el TLS
/// siempre se establece contra el hostname ORIGINAL — solo se evita el
/// DNS roto, la verificación de certificado queda intacta.
class DnsIndependiente {
  const DnsIndependiente._();

  /// Resuelve [host] por las rutas independientes; devuelve la primera
  /// IPv4 hallada o `null` si todas fallan. Nunca lanza.
  static Future<String?> resolver(String host) async {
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
            evento == RawSocketEvent.closed) {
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
}
