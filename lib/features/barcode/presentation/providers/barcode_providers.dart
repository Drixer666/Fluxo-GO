import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/features/barcode/data/barcode_scanner_service.dart';

/// Servicio de escaneo por cámara (HID no lo necesita: es teclado).
final barcodeScannerServiceProvider = Provider<BarcodeScannerService>((ref) {
  return BarcodeScannerService();
});
