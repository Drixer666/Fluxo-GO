import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/licencia/presentacion/conectividad_provider.dart';
import 'package:fluxo_go/licencia/presentacion/licencia_providers.dart';

/// Pantalla bloqueante para el plan Básico cuando el dispositivo no tiene
/// internet: el Básico es solo online (decisión del dueño) y esta barrera
/// evita que la app se use sin verificación de licencia.
///
/// Se monta dentro de un `Positioned.fill` en el Stack raíz. No tiene
/// botón de cierre: desaparece sola cuando vuelve la conexión.
class BarreraSinInternet extends ConsumerWidget {
  const BarreraSinInternet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.black.withValues(alpha: 0.72),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 380),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: cs.error.withValues(alpha: 0.4)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: cs.error.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.wifi_off_rounded,
                      size: 34,
                      color: cs.error,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Necesitas conexión a internet',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'El plan Básico de FluxoGO funciona solo con conexión. '
                    'Conéctate a wifi o datos móviles para seguir usando la '
                    'app y verificar tu licencia.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: FilledButton.icon(
                      onPressed: () {
                        // Re-consulta la conectividad y la licencia.
                        ref.invalidate(conectividadProvider);
                        ref.read(licenciaProvider.notifier).refrescar();
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      label: const Text('Reintentar conexión'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
