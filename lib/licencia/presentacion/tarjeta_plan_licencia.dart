import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/licencia/presentacion/licencia_providers.dart';
import 'package:fluxo_go/licencia/presentacion/modal_planes.dart';

/// Tarjeta con el plan activo, vencimiento y acceso al modal de mejora.
/// Se muestra en la pantalla de Cuenta (Ajustes → Correo y vinculación).
class TarjetaPlanLicencia extends ConsumerWidget {
  const TarjetaPlanLicencia({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(licenciaProvider);
    final licencia = estado.licencia;
    final cs = Theme.of(context).colorScheme;

    if (estado.cargando && licencia == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: _decoracion(cs),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            const SizedBox(width: 12),
            Text(
              'Consultando tu plan…',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (licencia == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: _decoracion(cs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Plan no disponible todavía',
              style: TextStyle(
                color: cs.onSurface,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Inicia sesión para activar tu prueba gratuita de 3 días '
              'con acceso completo.',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    ref.read(licenciaProvider.notifier).refrescar(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Reintentar'),
              ),
            ),
          ],
        ),
      );
    }

    final dias = licencia.diasRestantes;
    final Color colorEstado = licencia.activa
        ? const Color(0xFF2E9E6B)
        : cs.error;

    final String estadoTexto;
    if (!licencia.activa) {
      estadoTexto = 'Vencido · modo solo lectura';
    } else if (licencia.prueba) {
      estadoTexto = dias != null && dias >= 0
          ? 'Prueba gratuita · vence en $dias día${dias == 1 ? '' : 's'}'
          : 'Prueba gratuita activa';
    } else {
      estadoTexto = dias != null && dias >= 0
          ? 'Vence en $dias día${dias == 1 ? '' : 's'}'
          : 'Licencia vigente';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _decoracion(cs).copyWith(
        border: Border.all(color: colorEstado.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colorEstado.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  licencia.prueba
                      ? Icons.auto_awesome_rounded
                      : Icons.workspace_premium_rounded,
                  color: colorEstado,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Plan ${licencia.planEtiqueta}'
                      '${licencia.prueba ? ' · Prueba 3 días' : ''}',
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: colorEstado,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            estadoTexto,
                            style: TextStyle(
                              color: colorEstado,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (licencia.relojSospechoso) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.schedule_rounded, size: 16, color: cs.error),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Detectamos un cambio brusco en la fecha/hora del '
                    'dispositivo. Conéctate a internet para verificar tu '
                    'licencia con la hora oficial.',
                    style: TextStyle(color: cs.error, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: FilledButton.icon(
              onPressed: () => mostrarModalPlanes(
                context,
                planActual: licencia.plan,
                motivo: licencia.activa
                    ? 'Conoce los beneficios de cada plan.'
                    : 'Tu prueba venció. Mejora tu plan para seguir '
                          'guardando ventas, caja, inventario y clientes.',
              ),
              icon: const Icon(Icons.upgrade_rounded, size: 19),
              label: Text(
                licencia.activa ? 'Ver planes y renovar' : 'Mejorar mi plan',
              ),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _decoracion(ColorScheme cs) {
    return BoxDecoration(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: cs.outlineVariant),
    );
  }
}
