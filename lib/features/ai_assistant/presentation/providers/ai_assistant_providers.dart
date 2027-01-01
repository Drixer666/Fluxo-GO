import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/features/ai_assistant/data/datasources/ai_messages_datasource.dart';
import 'package:fluxo_go/features/ai_assistant/data/services/ai_assistant_config_service.dart';
import 'package:fluxo_go/features/ai_assistant/data/services/business_data_context_service.dart';
import 'package:fluxo_go/features/ai_assistant/domain/services/system_prompt_builder.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/features/settings/presentation/providers/negocio_providers.dart';

/// Configuración del Asistente IA (clave, modelo, caché de catálogo).
final aiAssistantConfigServiceProvider = Provider<AiAssistantConfigService>((
  ref,
) {
  return const AiAssistantConfigService();
});

/// Contador de versión de la configuración del Asistente: Ajustes lo
/// incrementa al guardar/borrar la clave o elegir modelo.
///
/// FIX 01-ene-2027: el shell construye TODAS sus ramas al iniciar
/// (`StatefulShellRoute.indexedStack`), así que la pantalla Asistente
/// carga su estado una sola vez en `initState` —antes de que el dueño
/// configure la clave— y al quedar viva nunca se enteraba del cambio
/// (quedaba "bloqueada" pidiendo una clave ya guardada). Esta pantalla
/// escucha este contador y recarga su estado sin recrearse.
final configIaVersionProvider = StateProvider<int>((ref) => 0);

/// Historial local (`ai_messages`), sobre la conexión única de Drift.
final aiMessagesDatasourceProvider = Provider<AiMessagesDatasource>((ref) {
  return AiMessagesDatasource(ref.watch(appDatabaseProvider));
});

/// Contexto de datos del negocio (solo lectura) para el Asistente.
final businessDataContextProvider = Provider<BusinessDataContextService>((ref) {
  return BusinessDataContextService(ref.watch(appDatabaseProvider));
});

/// System prompt dinámico: nombre del negocio, moneda y fecha/hora
/// locales. Se recalcula al pedir `.future` tras invalidar.
final systemPromptIaProvider = FutureProvider<String>((ref) async {
  final negocio = await ref.watch(negocioConfigProvider.future);
  return SystemPromptBuilder.construir(
    nombreNegocio: negocio.nombre,
    simboloMoneda: negocio.simboloMoneda,
    ahora: DateTime.now(),
  );
});

/// Resumen para la fila «Asistente IA» de Ajustes (rediseño 2027 §6.3):
/// «NVIDIA NIM · modelo», «Clave lista · sin modelo» o «Sin configurar».
final resumenIaProvider = FutureProvider<String>((ref) async {
  final config = ref.watch(aiAssistantConfigServiceProvider);
  final clave = await config.hayClave();
  if (!clave) return 'Sin configurar';
  final modelo = await config.modeloSeleccionado();
  if (modelo == null) return 'Clave lista · sin modelo';
  final idx = modelo.lastIndexOf('/');
  final corto = idx >= 0 && idx < modelo.length - 1
      ? modelo.substring(idx + 1)
      : modelo;
  return 'NVIDIA NIM · $corto';
});
