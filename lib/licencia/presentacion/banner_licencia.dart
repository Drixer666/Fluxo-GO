import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/app/routes/app_routes.dart';
import 'package:fluxo_go/licencia/presentacion/licencia_providers.dart';

/// Banner fijo de estado de licencia (instrucciones §3.2):
/// - Amarillo: vence en ≤3 días.
/// - Naranja: vencida pero dentro de los días de gracia.
/// - Rojo fijo: modo solo lectura (vencida sin gracia o reloj manipulado).
///
/// Se coloca en la parte superior del árbol de la app (fuera de las
/// rutas) y mide cero cuando la licencia está sana.
class BannerLicencia extends ConsumerWidget {
  const BannerLicencia({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(licenciaProvider);
    final l = estado.licencia;
    if (l == null) return const SizedBox.shrink();

    final bool rojo = estado.soloLectura;
    final bool naranja = !rojo && l.enGracia;
    final int? dias = l.diasRestantes;
    final bool amarillo =
        !rojo && !naranja && l.activa && dias != null && dias <= 3;

    if (!rojo && !naranja && !amarillo) return const SizedBox.shrink();

    final Color fondo = rojo
        ? const Color(0xFFB3261E)
        : naranja
        ? const Color(0xFFB26A00)
        : const Color(0xFF8A6D00);
    const Color texto = Colors.white;

    final String fecha = l.pagadoHasta == null
        ? ''
        : '${l.pagadoHasta!.day.toString().padLeft(2, '0')}/'
              '${l.pagadoHasta!.month.toString().padLeft(2, '0')}';

    final String mensaje = rojo
        ? (estado.motivoLectura.isEmpty
              ? 'Licencia vencida: la app está en modo solo lectura.'
              : estado.motivoLectura)
        : naranja
        ? 'Licencia vencida ($fecha): estás en días de gracia. Renueva para no perder acceso.'
        : 'Tu licencia vence el $fecha'
              '${dias != null && dias >= 0 ? ' (en $dias día${dias == 1 ? '' : 's'})' : ''}. Renueva por WhatsApp.';

    return Material(
      color: fondo,
      elevation: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            children: [
              Icon(
                rojo ? Icons.lock_clock_rounded : Icons.warning_amber_rounded,
                color: texto,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  mensaje,
                  style: const TextStyle(
                    color: texto,
                    fontSize: 12.5,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => appRouter.go('/cuenta'),
                style: TextButton.styleFrom(
                  foregroundColor: texto,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  rojo ? 'Renovar' : 'Ver plan',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
