import 'dart:async';
import 'dart:io';

import 'package:fluxo_go/features/ai_assistant/data/datasources/nim_client.dart';

/// Diagnóstico de red para el Asistente IA (fix 01-ene-2027).
///
/// Pasos cortos y legibles que distinguen entre:
/// 1. DNS del teléfono/red (falla en AMBOS dominios),
/// 2. bloqueo específico del dominio NVIDIA (falla solo el destino),
/// 3. firewall/red que bloquea la salida (DNS ok, TCP 443 falla),
/// 4. la API misma (todo ok → el error ya viene del cliente con
///    [HTTP status]).
///
/// Cada línea trae el detalle técnico breve (tipo de excepción +
/// primeros caracteres): el usuario las pega en el chat y la causa se
/// identifica al instante. Sin dependencias de Flutter.
class NimDiagnostics {
  const NimDiagnostics._();

  static const String hostNim = 'integrate.api.nvidia.com';
  static const String hostControl = 'google.com';

  /// Ejecuta los 3 pasos y devuelve las líneas del informe (español).
  static Future<List<String>> ejecutar({int puerto = 443}) async {
    final lineas = <String>[];
    lineas.add('1) DNS $hostControl (control):');
    lineas.addAll(await _dns(hostControl));
    lineas.add('2) DNS $hostNim (destino):');
    lineas.addAll(await _dns(hostNim));
    lineas.add('3) TCP $puerto a $hostNim:');
    lineas.addAll(await _tcp(hostNim, puerto));
    // 4) Ruta de respaldo de la app: DNS independiente (DoH 8.8.8.8 →
    //    UDP 1.1.1.1/8.8.8.8). Si esta línea sale OK, el Asistente
    //    funciona aunque el DNS del teléfono falle (reintento
    //    automático del cliente NIM).
    lineas.add('4) DNS independiente (respaldo de la app):');
    final ip = await NimClient.resolverIndependiente(hostNim);
    lineas.add(
      ip == null ? '   FALLO no se resolvió por DoH ni por UDP' : '   OK $ip',
    );
    return lineas;
  }

  static Future<List<String>> _dns(String host) async {
    try {
      final addr = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 10));
      final ips = addr.map((a) => a.address).join(', ');
      return ['   OK $ips'];
    } on TimeoutException {
      return ['   FALLO timeout (10 s)'];
    } catch (e) {
      return ['   FALLO ${_breve(e)}'];
    }
  }

  static Future<List<String>> _tcp(String host, int puerto) async {
    Socket? socket;
    try {
      socket = await Socket.connect(
        host,
        puerto,
        timeout: const Duration(seconds: 8),
      );
      return ['   OK conexión establecida'];
    } on TimeoutException {
      return ['   FALLO timeout (8 s) — firewall o red que bloquea el puerto'];
    } catch (e) {
      return ['   FALLO ${_breve(e)}'];
    } finally {
      socket?.destroy();
    }
  }

  static String _breve(Object e) {
    final texto = e.toString().replaceAll('\n', ' ').trim();
    return texto.length <= 120 ? texto : '${texto.substring(0, 120)}…';
  }
}
