/// Modelo de un pago Yape/Plin/Banco detectado en una notificación.
///
/// Es el contrato común entre el `NotificationListenerService` nativo
/// (Kotlin → EventChannel), los parsers de Dart, la cola local y el
/// cierre automático de ventas.
class PagoDetectado {
  const PagoDetectado({
    required this.paqueteApp,
    required this.origen,
    required this.monto,
    required this.recibidoEn,
    this.nombreRemitente,
    this.codigoSeguridad,
    this.titulo,
    this.textoOriginal,
    this.huella,
  });

  /// PackageName de la app que publicó la notificación (whitelist).
  final String paqueteApp;

  /// Etiqueta normalizada: `yape`, `plin`, `bbva`, `interbank`,
  /// `scotiabank`, `bcp`, `desconocido`.
  final String origen;
  final String? nombreRemitente;
  final double monto;
  final String? codigoSeguridad;
  final DateTime recibidoEn;
  final String? titulo;
  final String? textoOriginal;

  /// Huella de idempotencia (ver [PagoHuella]); se calcula al persistir.
  final String? huella;

  PagoDetectado copiarConHuella(String h) => PagoDetectado(
    paqueteApp: paqueteApp,
    origen: origen,
    monto: monto,
    recibidoEn: recibidoEn,
    nombreRemitente: nombreRemitente,
    codigoSeguridad: codigoSeguridad,
    titulo: titulo,
    textoOriginal: textoOriginal,
    huella: h,
  );
}

/// Apps oficiales cuyas notificaciones SÍ se procesan (instrucciones §5.3).
///
/// Los packageName de Yape/BCP/BBVA fueron verificados en dispositivo.
/// Interbank y Scotiabank quedan como candidatos provisionales: confírmalos
/// con una app real y muévelos a [paquetesVerificados] en cuanto lleguen
/// capturas (no bloquea el resto del flujo).
class AppsPago {
  const AppsPago._();

  static const String yape = 'com.bcp.innovacxion.yapeapp';
  static const String bcp = 'com.bcp.bank.bcp';
  static const String bbva = 'com.bbva.nxt_peru';

  /// Provisional (confirmar en dispositivo real).
  static const String interbank = 'pe.com.interbank.mobilebanking';

  /// Provisional (confirmar en dispositivo real).
  static const String scotiabank = 'com.scotiabank.peru.app';

  /// Solo estas apps (verificadas) activan el parser.
  static const Set<String> paquetesVerificados = {yape, bcp, bbva};

  /// Whitelist completa, incluidos los provisionales configurables.
  static const Map<String, String> paqueteAOrigen = {
    yape: 'yape',
    bcp: 'bcp',
    bbva: 'bbva',
    interbank: 'interbank',
    scotiabank: 'scotiabank',
  };

  static bool permitido(String packageName) =>
      paqueteAOrigen.containsKey(packageName);

  static String origenDe(String packageName) =>
      paqueteAOrigen[packageName] ?? 'desconocido';
}

/// Huella de idempotencia (§5.5):
/// `sha256(packageName + monto + (codigo ?? '') + postTime redondeado al minuto)`.
///
/// Se implementa sin dependencias externas: la capa de datos crea el hash
/// real con `package:crypto`; esta función solo compone la entrada canónica.
class PagoHuella {
  const PagoHuella._();

  static String entrada({
    required String paqueteApp,
    required double monto,
    String? codigo,
    required DateTime postTime,
  }) {
    final y = postTime.toUtc().year.toString().padLeft(4, '0');
    final mo = postTime.toUtc().month.toString().padLeft(2, '0');
    final d = postTime.toUtc().day.toString().padLeft(2, '0');
    final h = postTime.toUtc().hour.toString().padLeft(2, '0');
    final mi = postTime.toUtc().minute.toString().padLeft(2, '0');
    final minuto = '$y$mo$d$h$mi';
    final montoTxt = monto.toStringAsFixed(2);
    return '$paqueteApp|$montoTxt|${codigo ?? ''}|$minuto';
  }
}

/// Normaliza montos en formatos peruanos mixtos:
/// `"1,250.00"` → 1250.00 · `"15,50"` → 15.50 · `"15.50"` → 15.50.
class MontoPago {
  const MontoPago._();

  static double? parsear(String? crudo) {
    if (crudo == null) return null;
    var s = crudo.replaceAll(RegExp(r'[^\d.,]'), '');
    if (s.isEmpty) return null;
    final tieneComa = s.contains(',');
    final tienePunto = s.contains('.');
    if (tieneComa && tienePunto) {
      // El separador de miles es el que aparece antes (o con más repetición).
      final ultimaComa = s.lastIndexOf(',');
      final ultimoPunto = s.lastIndexOf('.');
      if (ultimaComa > ultimoPunto) {
        // coma decimal: "1.250,50"
        s = s.replaceAll('.', '').replaceAll(',', '.');
      } else {
        // punto decimal: "1,250.50"
        s = s.replaceAll(',', '');
      }
    } else if (tieneComa) {
      // Una sola coma: si hay >2 dígitos tras la última coma suele ser miles.
      final partes = s.split(',');
      final ultimo = partes.last;
      if (ultimo.length == 3 && partes.length > 1) {
        s = s.replaceAll(',', '');
      } else {
        s = s.replaceAll(',', '.');
      }
    }
    // Descarta separadores que hayan quedado en los extremos (p. ej. el
    // punto final de la oración capturado por la regex del monto).
    s = s.replaceAll(RegExp(r'^[.,]+|[.,]+$'), '');
    return double.tryParse(s);
  }
}
