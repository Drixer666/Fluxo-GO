import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/features/settings/data/datasources/metodos_pago_datasource.dart';
import 'package:fluxo_go/features/settings/domain/entities/metodo_pago.dart';

/// Datasource de medios de pago sobre la MISMA [appDatabaseProvider].
final metodosPagoDatasourceProvider = Provider<MetodosPagoDatasource>((ref) {
  return MetodosPagoDatasource(ref.watch(appDatabaseProvider));
});

/// Medios de pago configurables ordenados (defaults asegurados al leer).
/// Invalidar tras crear/editar/reordenar/activar desde Ajustes.
final metodosPagoProvider = FutureProvider<List<MetodoPago>>((ref) {
  return ref.watch(metodosPagoDatasourceProvider).listar();
});

/// Solo los medios activos (selector del POS).
final metodosActivosProvider = FutureProvider<List<MetodoPago>>((ref) async {
  final todos = await ref.watch(metodosPagoProvider.future);
  return todos.where((m) => m.activo).toList();
});

/// Mapa código → etiqueta legible (tickets/reportes con medios custom).
final etiquetasMetodoProvider = FutureProvider<Map<String, String>>((
  ref,
) async {
  final todos = await ref.watch(metodosPagoProvider.future);
  return {for (final m in todos) m.codigo: m.nombre};
});
