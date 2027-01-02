import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ajustes persistentes del aviso por voz (instrucciones §7).
class VozAjustes {
  const VozAjustes({
    this.activada = true,
    this.decirNombre = true,
    this.volumen = 1.0,
  });

  final bool activada;
  final bool decirNombre;
  final double volumen;

  VozAjustes copyWith({bool? activada, bool? decirNombre, double? volumen}) =>
      VozAjustes(
        activada: activada ?? this.activada,
        decirNombre: decirNombre ?? this.decirNombre,
        volumen: volumen ?? this.volumen,
      );

  static const _kAct = 'voz_activada';
  static const _kNombre = 'voz_decir_nombre';
  static const _kVol = 'voz_volumen';

  static Future<VozAjustes> cargar() async {
    try {
      final p = await SharedPreferences.getInstance();
      return VozAjustes(
        activada: p.getBool(_kAct) ?? true,
        decirNombre: p.getBool(_kNombre) ?? true,
        volumen: p.getDouble(_kVol) ?? 1.0,
      );
    } catch (_) {
      return const VozAjustes();
    }
  }

  Future<void> guardar() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kAct, activada);
      await p.setBool(_kNombre, decirNombre);
      await p.setDouble(_kVol, volumen);
    } catch (_) {
      /* preferencias no críticas */
    }
  }
}

/// Aviso por voz de pagos Yape/Plin/Banco. Cola secuencial: si llegan
/// varios pagos seguidos, los dice uno tras otro sin cortarlos (§7).
class PagoVozService {
  PagoVozService._();
  static final PagoVozService instance = PagoVozService._();

  final FlutterTts _tts = FlutterTts();
  final List<String> _cola = <String>[];
  bool _iniciado = false;
  bool _hablando = false;
  VozAjustes _ajustes = const VozAjustes();

  VozAjustes get ajustes => _ajustes;

  Future<void> init() async {
    if (_iniciado) return;
    _iniciado = true;
    _ajustes = await VozAjustes.cargar();
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.0);
      await _tts.setVolume(_ajustes.volumen);
      // es-PE primero; algunos motores no lo traen → fallback.
      final langs = ['es-PE', 'es-US', 'es-ES'];
      for (final l in langs) {
        try {
          final r = await _tts.setLanguage(l);
          if (r == 1 || r == true) break;
        } catch (_) {
          /* intenta siguiente */
        }
      }
    } catch (e) {
      debugPrint('PagoVozService.init: $e');
    }
  }

  Future<void> actualizar(VozAjustes a) async {
    _ajustes = a;
    await a.guardar();
    try {
      await _tts.setVolume(a.volumen.clamp(0.0, 1.0));
    } catch (_) {}
  }

  /// Texto del monto según el documento: 15.50 → "15 con 50"; 15.00 → "15".
  static String montoAVoz(double monto) {
    final entero = monto.truncate();
    final centavos = ((monto - entero) * 100).round().clamp(0, 99);
    if (centavos == 0) return '$entero soles';
    return '$entero con $centavos soles';
  }

  /// Construye y encola el aviso de un pago detectado.
  Future<void> anunciarPago({
    required String origen,
    String? nombre,
    required double monto,
  }) async {
    await init();
    if (!_ajustes.activada) return;
    final o = _etiquetaOrigen(origen);
    final montoTxt = montoAVoz(monto);
    final conNombre =
        _ajustes.decirNombre && nombre != null && nombre.trim().isNotEmpty;
    final frase = conNombre
        ? '$o recibido. ${nombre.trim()} pagó $montoTxt.'
        : '$o recibido. Pago de $montoTxt.';
    _encolar(frase);
  }

  /// Frase de prueba desde Ajustes.
  Future<void> probar() async {
    await init();
    _encolar('Yape recibido. Juan Pérez pagó 15 soles.');
  }

  String _etiquetaOrigen(String o) {
    final s = o.toLowerCase();
    if (s.contains('plin')) return 'Plin';
    if (s.contains('yape')) return 'Yape';
    if (s.contains('bbva')) return 'BBVA';
    if (s.contains('interbank')) return 'Interbank';
    if (s.contains('scotia')) return 'Scotiabank';
    if (s.contains('bcp') || s.contains('banco de credito')) return 'BCP';
    return 'Pago';
  }

  void _encolar(String frase) {
    _cola.add(frase);
    if (!_hablando) _procesar();
  }

  Future<void> _procesar() async {
    _hablando = true;
    while (_cola.isNotEmpty) {
      final f = _cola.removeAt(0);
      try {
        await _tts.speak(f);
      } catch (e) {
        debugPrint('PagoVozService.speak: $e');
      }
    }
    _hablando = false;
  }

  Future<void> detener() async {
    _cola.clear();
    try {
      await _tts.stop();
    } catch (_) {}
    _hablando = false;
  }
}
