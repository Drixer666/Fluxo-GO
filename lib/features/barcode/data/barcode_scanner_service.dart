import 'package:barcode_scan2/barcode_scan2.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';

/// Servicio de escaneo con cámara (`barcode_scan2`).
///
/// Los lectores HID (USB/Bluetooth/Wi-Fi) no pasan por aquí: actúan como
/// teclado y escriben en el campo de búsqueda del POS (enter = agregar).
/// Este servicio es el respaldo por cámara.
class BarcodeScannerService {
  /// Normaliza un resultado crudo: solo `ResultType.Barcode` con contenido
  /// no vacío produce código; cancelado/error/vacío → null.
  static String? normalizar(ResultType tipo, String contenido) {
    if (tipo != ResultType.Barcode) return null;
    final limpio = contenido.trim();
    return limpio.isEmpty ? null : limpio;
  }

  /// Abre el escáner de cámara y devuelve el código, o null si se cancela.
  ///
  /// Lanza [HardwareException] si la plataforma falla (p. ej. sin cámara).
  Future<String?> escanearConCamara() async {
    try {
      final resultado = await BarcodeScanner.scan();
      return normalizar(resultado.type, resultado.rawContent);
    } catch (e, s) {
      throw HardwareException('No se pudo escanear con la cámara: $e', s);
    }
  }
}
