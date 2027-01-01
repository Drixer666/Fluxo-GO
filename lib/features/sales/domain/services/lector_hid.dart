import 'package:flutter/services.dart';

/// Detección de escáner de código de barras HID (Fase 6.4).
///
/// Un lector HID escribe como un teclado: caracteres muy rápidos y
/// consecutivos terminados en Enter/Tab. Este buffer distingue ese patrón
/// de la digitación humana (más lenta) y entrega el código completo solo
/// cuando la secuencia parece un escaneo —sin interferir con lo que el
/// dueño teclea en campos o diálogos (las guardas de foco/vive-la-ruta
/// viven en la pantalla POS).
///
/// Lógica pura y testeable: la pantalla alimenta [procesarTecla] con cada
/// tecla física y usa el código devuelto.
class LectorHidScanner {
  LectorHidScanner({
    this.longitudMinima = 4,
    this.duracionMaximaMs = 2000,
    this.gapMaximoMs = 150,
  });

  /// Mínimo de caracteres para considerar un código (los códigos reales
  /// EAN/UPC tienen 8-13; 4 descarta pulsaciones sueltas).
  final int longitudMinima;

  /// Duración total máxima de la secuencia (ms): un lector HID termina
  /// rápido; una persona no.
  final int duracionMaximaMs;

  /// Separación máxima entre caracteres consecutivos (ms): tipado humano
  /// típico > 200 ms/tecla; lectores HID ~10-100 ms/tecla.
  final int gapMaximoMs;

  final List<String> _buffer = [];
  int? _primeraMs;
  int _ultimaMs = 0;

  /// Procesa una tecla FÍSICA presionada (llamar solo en KeyDown sin
  /// repetición). Devuelve el código completo cuando la secuencia
  /// termina en Enter/Tab y cumple el patrón HID; `null` en cualquier
  /// otro caso (la secuencia continúa o se descarta).
  ///
  /// [ahoraMs] = `DateTime.now().millisecondsSinceEpoch` (inyectable en
  /// tests).
  String? procesarTecla(
    LogicalKeyboardKey tecla, {
    required bool shift,
    required int ahoraMs,
  }) {
    if (tecla == LogicalKeyboardKey.enter ||
        tecla == LogicalKeyboardKey.numpadEnter ||
        tecla == LogicalKeyboardKey.tab) {
      final codigo = _evaluar();
      limpiar();
      return codigo;
    }
    final caracter = caracterDe(tecla, shift: shift);
    if (caracter == null) {
      // Tecla ajena al patrón (flechas, Escape, etc.): secuencia rota.
      limpiar();
      return null;
    }
    if (_buffer.isEmpty) _primeraMs = ahoraMs;
    _buffer.add(caracter);
    _ultimaMs = ahoraMs;
    return null;
  }

  /// Descarta la secuencia en curso (p. ej. al perder foco la pantalla).
  void limpiar() {
    _buffer.clear();
    _primeraMs = null;
    _ultimaMs = 0;
  }

  String? _evaluar() {
    if (_buffer.length < longitudMinima || _primeraMs == null) return null;
    final span = _ultimaMs - _primeraMs!;
    if (span > duracionMaximaMs) return null;
    final gap = span / (_buffer.length - 1);
    if (gap > gapMaximoMs) return null;
    return _buffer.join();
  }

  /// Carácter imprimible de una tecla física (dígitos del teclado
  /// principal y numérico, letras a-z con mayúsculas si [shift]).
  /// `null` = tecla que interrumpe la secuencia.
  static String? caracterDe(LogicalKeyboardKey tecla, {required bool shift}) {
    final base = _mapaCaracteres[tecla];
    if (base == null) return null;
    return shift ? base.toUpperCase() : base;
  }

  static const Map<LogicalKeyboardKey, String> _mapaCaracteres = {
    LogicalKeyboardKey.digit0: '0',
    LogicalKeyboardKey.digit1: '1',
    LogicalKeyboardKey.digit2: '2',
    LogicalKeyboardKey.digit3: '3',
    LogicalKeyboardKey.digit4: '4',
    LogicalKeyboardKey.digit5: '5',
    LogicalKeyboardKey.digit6: '6',
    LogicalKeyboardKey.digit7: '7',
    LogicalKeyboardKey.digit8: '8',
    LogicalKeyboardKey.digit9: '9',
    LogicalKeyboardKey.numpad0: '0',
    LogicalKeyboardKey.numpad1: '1',
    LogicalKeyboardKey.numpad2: '2',
    LogicalKeyboardKey.numpad3: '3',
    LogicalKeyboardKey.numpad4: '4',
    LogicalKeyboardKey.numpad5: '5',
    LogicalKeyboardKey.numpad6: '6',
    LogicalKeyboardKey.numpad7: '7',
    LogicalKeyboardKey.numpad8: '8',
    LogicalKeyboardKey.numpad9: '9',
    LogicalKeyboardKey.keyA: 'a',
    LogicalKeyboardKey.keyB: 'b',
    LogicalKeyboardKey.keyC: 'c',
    LogicalKeyboardKey.keyD: 'd',
    LogicalKeyboardKey.keyE: 'e',
    LogicalKeyboardKey.keyF: 'f',
    LogicalKeyboardKey.keyG: 'g',
    LogicalKeyboardKey.keyH: 'h',
    LogicalKeyboardKey.keyI: 'i',
    LogicalKeyboardKey.keyJ: 'j',
    LogicalKeyboardKey.keyK: 'k',
    LogicalKeyboardKey.keyL: 'l',
    LogicalKeyboardKey.keyM: 'm',
    LogicalKeyboardKey.keyN: 'n',
    LogicalKeyboardKey.keyO: 'o',
    LogicalKeyboardKey.keyP: 'p',
    LogicalKeyboardKey.keyQ: 'q',
    LogicalKeyboardKey.keyR: 'r',
    LogicalKeyboardKey.keyS: 's',
    LogicalKeyboardKey.keyT: 't',
    LogicalKeyboardKey.keyU: 'u',
    LogicalKeyboardKey.keyV: 'v',
    LogicalKeyboardKey.keyW: 'w',
    LogicalKeyboardKey.keyX: 'x',
    LogicalKeyboardKey.keyY: 'y',
    LogicalKeyboardKey.keyZ: 'z',
  };
}
