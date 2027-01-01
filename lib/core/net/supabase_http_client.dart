import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'package:fluxo_go/core/net/dns_independiente.dart';

/// Cliente HTTP para Supabase con respaldo de DNS independiente.
///
/// Fix del "Sin conexión: no se pudo contactar a Supabase" en teléfonos
/// con DNS roto/filtrado (mismo patrón ya probado en el cliente NIM):
/// [Supabase.initialize] acepta un `httpClient` propio, así que se
/// inyecta un [IOClient] sobre un [HttpClient] cuya `connectionFactory`
/// resuelve el host con el DNS del sistema y, si falla, con DNS
/// independiente (DoH 8.8.8.8 + UDP 1.1.1.1/8.8.8.8).
///
/// La conexión TCP va a la IP resuelta, pero el TLS se establece contra
/// el hostname ORIGINAL (`SecureSocket.secure(host: …)`): SNI y
/// verificación de certificado intactos — solo se evita el DNS roto.
/// (Con `connectionFactory` presente, dart:io usa el socket tal cual —
/// verificado en `http_impl.dart` del SDK — por eso el SecureSocket se
/// establece aquí dentro.)
///
/// Cubre TODO el tráfico HTTP de Supabase: auth (OTP), sync (PostgREST),
/// storage (logo) y functions. El realtime (WebSocket) usa su propia
/// resolución y no es crítico: el sync de Fluxo GO es push/pull HTTP.
///
/// Nota: con `connectionFactory` el proxy del sistema no se aplica; los
/// teléfonos Android no lo usan con dart:io de todos modos.
http.Client supabaseHttpClientConDoh() {
  final inner = HttpClient();
  inner.connectionFactory = (url, _, __) async {
    final host = url.host;
    final puerto = url.port;

    // 1) DNS del sistema (rápido cuando funciona).
    String? ip;
    try {
      final addr = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 5));
      if (addr.isNotEmpty) {
        // IPv4 primero (las redes IPv6-only con NAT64 son la norma en
        // móviles; un AAAA sin ruta real solo añadiría latencia).
        final v4 = addr.where((a) => a.type == InternetAddressType.IPv4);
        ip = (v4.isNotEmpty ? v4.first : addr.first).address;
      }
    } catch (_) {
      // DNS del sistema falló (EAI_NODATA, timeout…) → respaldo.
    }

    // 2) Respaldo independiente (DoH + UDP a literales).
    ip ??= await DnsIndependiente.resolver(host);
    if (ip == null) {
      throw SocketException(
        'Failed host lookup: $host '
        '(el DNS del sistema y el independiente fallaron)',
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
