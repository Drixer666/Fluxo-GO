import 'package:audioplayers/audioplayers.dart';

/// Feedback sonoro de baja latencia (éxito / error / alerta de stock).
///
/// Los WAV viven en `assets/sounds/` y se declaran en `pubspec.yaml`.
/// Un único reproductor se reutiliza para no abrir canales de audio por toque.
class SoundFeedback {
  final AudioPlayer _player = AudioPlayer();

  /// Campana de cobro exitoso (tono agudo ascendente).
  Future<void> success() => _play('sounds/success.wav');

  /// Error de validación o de persistencia.
  Future<void> error() => _play('sounds/error.wav');

  /// Alerta no bloqueante (p. ej. stock negativo al cobrar).
  Future<void> alert() => _play('sounds/alert.wav');

  Future<void> _play(String asset) async {
    try {
      await _player.stop();
      await _player.play(AssetSource(asset));
    } catch (_) {
      // Sin audio disponible el POS sigue operando: el feedback sonoro
      // es complementario, nunca bloquea la venta.
    }
  }

  Future<void> dispose() => _player.dispose();
}
