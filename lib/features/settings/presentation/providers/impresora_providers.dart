import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/features/settings/data/services/impresora_termica_service.dart';

/// Servicio de transporte Bluetooth a la impresora térmica.
final impresoraTermicaServiceProvider = Provider<ImpresoraTermicaService>((
  ref,
) {
  return ImpresoraTermicaService();
});

/// Configuración de impresora guardada en este dispositivo
/// (invalidar tras guardar desde Ajustes).
final impresoraConfigProvider = FutureProvider<ImpresoraConfig?>((ref) {
  return ref.watch(impresoraTermicaServiceProvider).leerConfig();
});
