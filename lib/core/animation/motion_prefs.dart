import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferencia in-app de "reducir movimiento".
///
/// Se persiste con `shared_preferences` (ya dependencia del proyecto;
/// cero dependencias nuevas). [notifier] permite que los widgets
/// (AppBackground) reaccionen al instante sin reconstruir el DI.
///
/// La preferencia del SISTEMA (quitar animaciones,
/// `MediaQuery.disableAnimations`) se combina en cada punto de uso:
/// el movimiento se reduce si CUALQUIERA de las dos está activa.
class MotionPrefs {
  MotionPrefs._();

  static const String _key = 'reduce_motion';

  /// Valor vigente (inmutable desde fuera; usar [set]).
  static final ValueNotifier<bool> notifier = ValueNotifier<bool>(false);

  static bool get reduceMotion => notifier.value;

  /// Carga el valor persistido al arranque (best-effort: si falla,
  /// se conserva el movimiento activado).
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      notifier.value = prefs.getBool(_key) ?? false;
    } catch (e) {
      debugPrint('MotionPrefs.load falló (se mantiene movimiento): $e');
    }
  }

  /// Cambia la preferencia y la persiste.
  static Future<void> set(bool value) async {
    notifier.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (e) {
      debugPrint('MotionPrefs.set no pudo persistir: $e');
    }
  }
}
