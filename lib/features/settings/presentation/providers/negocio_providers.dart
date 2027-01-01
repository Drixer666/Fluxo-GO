import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/features/settings/data/datasources/negocio_config_datasource.dart';
import 'package:fluxo_go/features/settings/domain/entities/negocio_config.dart';

/// Datasource de la configuración del negocio sobre la MISMA
/// [appDatabaseProvider] de Ventas (única conexión a `fluxo_go.db`).
final negocioConfigDatasourceProvider = Provider<NegocioConfigDatasource>((
  ref,
) {
  return NegocioConfigDatasource(ref.watch(appDatabaseProvider));
});

/// Configuración del negocio (nombre, moneda, teléfono, logo).
///
/// La raíz (`app.dart`) la observa para: (a) mostrar el onboarding la
/// primera vez, (b) aplicar el símbolo de moneda a [CurrencyUtils].
final negocioConfigProvider = FutureProvider<NegocioConfig>((ref) {
  return ref.watch(negocioConfigDatasourceProvider).leer();
});
