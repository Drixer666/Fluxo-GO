import 'package:fluxo_go/features/antifraude/dominio/pago_detectado.dart';

/// Parser de notificaciones de pago Yape / Plin / bancos.
///
/// Entrada: el `packageName` de la app emisora más el título y texto de la
/// notificación (lo que entrega el `NotificationListenerService` nativo).
/// Salida: un [PagoDetectado] si corresponde a un PAGO RECIBIDO de una app
/// en la whitelist, o `null` si se ignora (app no permitida, pago enviado,
/// monto ilegible o texto sin patrón de recepción).
///
/// Los regex de Yape/BCP se basan en el texto de ejemplo del documento y en
/// formatos públicos; los de Interbank/Scotiabank/Plin son provisionales
/// hasta contar con capturas reales (instrucciones §5.4).
class ParserNotificacionPago {
  const ParserNotificacionPago._();

  // El grupo numérico debe terminar en dígito: así el punto final de la
  // oración ("S/ 15.50. El cód...") no se traga como parte del monto.
  static final RegExp _montoYape = RegExp(
    r'[Ss]\s*[/／]\s*\.?\s*([0-9][0-9.,]*[0-9]|[0-9])',
  );

  static final RegExp _codigoSeg = RegExp(
    r'c[oó]d(?:igo|\.)?\s*(?:de\s*seguridad)?\s*es?\s*[:.]?\s*(\d{3,6})',
    caseSensitive: false,
  );

  // Yape enmascara el apellido con '*' (p. ej. "Cristina Qui*"); se admite
  // ese carácter dentro del nombre y se limpia al normalizar.
  static final RegExp _nombreYape = RegExp(
    r'([A-ZÁÉÍÓÚÑ][\wÁÉÍÓÚÑ\.\s\*\-]{1,42}?)\s+te\s+envi[oó]',
    caseSensitive: false,
  );

  static final RegExp _enviado = RegExp(
    r'\benviaste\b|\btransferiste\b|\bpago\s+enviado\b|\benv[ií]o\s+exitoso\b',
    caseSensitive: false,
  );

  static final RegExp _recibido = RegExp(
    r'te\s+envi[oó]|recibiste|recibi[oó]|abono|dep[oó]sito|'
    r'te\s+transfirieron|transferencia\s+recibida|pago\s+recibido|'
    r'ingreso\s+de\s+dinero',
    caseSensitive: false,
  );

  /// Punto de entrada único.
  static PagoDetectado? parsear({
    required String packageName,
    String? titulo,
    required String texto,
    DateTime? postTime,
  }) {
    if (!AppsPago.permitido(packageName)) return null;

    final origen = AppsPago.origenDe(packageName);
    final t = texto.trim();
    if (t.isEmpty) return null;

    final combinado = '${titulo ?? ''} $t';

    // Ignorar pagos ENVIADOS (salidas), aunque el texto mencione "pago".
    if (_enviado.hasMatch(combinado) &&
        !RegExp(r'te\s+envi[oó]').hasMatch(combinado)) {
      return null;
    }

    final esYape = origen == 'yape';
    final monto = _extraerMonto(combinado);
    if (monto == null || monto <= 0) return null;

    // Debe parecerse a un pago recibido.
    if (!_recibido.hasMatch(combinado)) return null;

    var nombre = esYape
        ? _nombreYape.firstMatch(t)?.group(1)
        : _nombreGenerico(combinado);
    if (nombre != null) {
      // Quita el asterisco de apellido enmascarado y normaliza espacios.
      nombre = nombre
          .replaceAll('*', ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }
    final codigo = _codigoSeg.firstMatch(combinado)?.group(1);
    final ahora = postTime ?? DateTime.now();

    return PagoDetectado(
      paqueteApp: packageName,
      origen: origen,
      nombreRemitente: (nombre != null && nombre.isNotEmpty) ? nombre : null,
      monto: monto,
      codigoSeguridad: codigo,
      recibidoEn: ahora,
      titulo: titulo,
      textoOriginal: texto,
    );
  }

  static double? _extraerMonto(String texto) {
    final m = _montoYape.firstMatch(texto);
    if (m == null) return null;
    return MontoPago.parsear(m.group(1));
  }

  /// Nombre provisional en notificaciones bancarias: texto tras
  /// "de"/"desde"/"ordenante". Se refinará con capturas reales.
  static String? _nombreGenerico(String texto) {
    final m = RegExp(
      r'(?:de|desde|ordenante|cliente)\s+([A-ZÁÉÍÓÚÑ][\wÁÉÍÓÚÑ\.\s]{1,40}?)\s+(?:por|S/|soles|\.)',
      caseSensitive: false,
    ).firstMatch(texto);
    return m?.group(1)?.trim();
  }
}
