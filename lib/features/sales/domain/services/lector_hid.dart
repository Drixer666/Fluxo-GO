import 'package:flutter/services.dart';

/// Detección de escáner de código de barras HID (Fase 6.4).
///
/// Un lector HID escribe como un teclado: caracteres muy rápidos y
/// consecutivos terminados en Enter/Tab. Este buffer distingue ese patrón
/// de la digitación humana (más lenta) y entrega el código completo solo
/// cuando la secuencia parece un escaneo —sin interferir con lo que el
/// dueño teclea en campos o diálogos (las guardas de foco/ruta viven en
/// la pantalla POS).
///
/// Trabaja con [KeyEvent.character] (el carácter que el framework ya
/// resuelve según layout y shift —no hay mapa de teclas propio): la
/// tecla física solo se usa para reconocer terminadores (Enter/Tab),
/// modificadores (ruido que no corta la secuencia) y teclas ajenas
/// (Escape, flechas… que sí la cortan).
///
/// Lógica pura y testeable: la pantalla alimenta [procesarTecla] con
/// cada evento y usa el código devuelto.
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

  /// Procesa la tecla física presionada (llamar solo con KeyDown reales,
  /// sin repetición ni eventos sintetizados). Devuelve el código completo
  /// cuando la secuencia termina en Enter/Tab y cumple el patrón HID;
  /// `null` en cualquier otro caso (la secuencia continúa o se descarta).
  ///
  /// [character] es `KeyEvent.character` (nulo en modificadores y teclas
  /// sin representación). [ahoraMs] = `event.timeStamp.inMilliseconds`
  /// (inyectable en tests).
  String? procesarTecla(
    LogicalKeyboardKey tecla, {
    required String? character,
    required int ahoraMs,
  }) {
    if (tecla == LogicalKeyboardKey.enter ||
        tecla == LogicalKeyboardKey.numpadEnter ||
        tecla == LogicalKeyboardKey.tab) {
      final codigo = _evaluar();
      limpiar();
      return codigo;
    }
    if (_esModificador(tecla)) return null; // shift/capsLock: ruido.
    if (character != null &&
        character.length == 1 &&
        _alphanumerico(character)) {
      if (_buffer.isEmpty) _primeraMs = ahoraMs;
      _buffer.add(character);
      _ultimaMs = ahoraMs;
    } else {
      // Tecla sin carácter imprimible (Escape, flechas, F-keys…):
      // la secuencia se corta.
      limpiar();
    }
    return null;
  }

  /// Descarta la secuencia en curso (p. ej. al salir de la pantalla).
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

  static bool _esModificador(LogicalKeyboardKey tecla) =>
      tecla == LogicalKeyboardKey.shiftLeft ||
      tecla == LogicalKeyboardKey.shiftRight ||
      tecla == LogicalKeyboardKey.capsLock ||
      tecla == LogicalKeyboardKey.numLock ||
      tecla == LogicalKeyboardKey.scrollLock;

  static bool _alphanumerico(String c) {
    final u = c.codeUnitAt(0);
    return (u >= 0x30 && u <= 0x39) || // 0-9
        (u >= 0x41 && u <= 0x5A) || // A-Z
        (u >= 0x61 && u <= 0x7A); // a-z
  }
}
