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
