import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Export central de proveedores de Riverpod (único sistema DI).
///
/// Cada feature expondrá sus propios `NotifierProvider`, `StateNotifierProvider`
/// o `FutureProvider` aquí o en sus propios archivos de providers.
/// Este archivo sólo agrupa los proveedores globales/core.

// Proveedor de contenedor (se usa en main.dart mediante ProviderScope)
final appContainerProvider = Provider<void>((ref) {
  // Placeholder para inicialización global de DI si fuera necesario.
  return null;
});
