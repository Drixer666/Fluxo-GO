import 'package:flutter/services.dart';

/// Limpia la región de composición del IME (el texto subrayado que mantiene
/// Gboard/Motorola mientras predice) en cada edición.
///
/// Por el bug abierto de Flutter + Gboard (#81314 / #19743), al puls
/// retroceso el IME conserva una región de composición obsoleta y, al
/// volver a teclear, reinserta el texto supuestamente borrado: el campo
/// "borra" visualmente pero el texto reaparece y solo crece.
///
/// El propio `EditableText` documenta que **limpiar** la región de
/// composición desde un [TextInputFormatter] es la operación segura (a
/// diferencia de modificar el texto, que sí entra en bucle con Gboard).
/// Al colapsar `composing` a [TextRange.empty], cada tramo queda
/// confirmado y el retroceso borra caracteres reales. Los campos donde se
/// aplica son cortos y no necesitan composición predictiva (correo, código
/// OTP, nombres, teléfono).
class SinComposicionFormatter extends TextInputFormatter {
  const SinComposicionFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.composing.isValid && !newValue.composing.isCollapsed) {
      return newValue.copyWith(composing: TextRange.empty);
    }
    return newValue;
  }
}
