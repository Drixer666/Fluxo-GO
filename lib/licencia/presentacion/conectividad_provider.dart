import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/core/config/supabase_config.dart';

/// Estado de conexión a internet del dispositivo.
///
/// `true` = hay alguna ruta de red (wifi/datos); `false` = sin red.
/// En builds sin Supabase configurado (tests/CI sin defines) se reporta
/// siempre `true` para no activar barreras ni tocar plugins nativos.
final conectividadProvider = StreamProvider<bool>((ref) async* {
  if (!SupabaseConfig.isConfigured) {
    yield true;
    return;
  }
  final connectivity = Connectivity();
  final inicial = await connectivity.checkConnectivity();
  yield !inicial.contains(ConnectivityResult.none);
  yield* connectivity.onConnectivityChanged.map(
    (resultados) => !resultados.contains(ConnectivityResult.none),
  );
});
