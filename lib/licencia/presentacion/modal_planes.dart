import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Número oficial de renovaciones/soporte del dueño (WhatsApp Perú).
const String kWhatsAppRenovaciones = '51983741381';
const String kWhatsAppMostrar = '+51 983 741 381';

/// Muestra la hoja de planes. [motivo] explica qué función quedó
/// bloqueada (p. ej. "Sincronizar con la nube").
Future<void> mostrarModalPlanes(
  BuildContext context, {
  String? motivo,
  String? planActual,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _HojaPlanes(motivo: motivo, planActual: planActual),
  );
}

class _HojaPlanes extends StatelessWidget {
  const _HojaPlanes({this.motivo, this.planActual});

  final String? motivo;
  final String? planActual;

  Future<void> _contratar(BuildContext context, String plan) async {
    // Sin url_launcher en el proyecto: se copia el mensaje con el enlace
    // directo a WhatsApp para que el dueño lo pegue/envié con un toque.
    final texto =
        'Hola FluxoGO, quiero mejorar mi plan a $plan. '
        'Mi correo de cuenta es: \n'
        'https://wa.me/$kWhatsAppRenovaciones';
    await Clipboard.setData(ClipboardData(text: texto));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Copiado. Escríbenos al $kWhatsAppMostrar por WhatsApp '
            'indicando el plan $plan.',
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    // Cierra la hoja para que el usuario vaya a WhatsApp.
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final alto = MediaQuery.sizeOf(context).height;
    return Container(
      constraints: BoxConstraints(maxHeight: alto * 0.9),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: cs.onSurfaceVariant.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.workspace_premium_rounded,
                      color: cs.primary,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mejora tu plan',
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          motivo == null || motivo!.isEmpty
                              ? 'Desbloquea todo el potencial de FluxoGO.'
                              : motivo!,
                          style: TextStyle(
                            color: cs.onSurfaceVariant,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _TarjetaPlan(
                nombre: 'Básico',
                precio: 'S/ 35',
                periodo: '/mes',
                destacado: false,
                esActual: planActual == 'basico',
                funciones: const [
                  'Punto de venta, caja, inventario y clientes',
                  'Respaldo y restauración por archivo ZIP',
                  'Funciona solo con conexión a internet',
                  '1 negocio · soporte por WhatsApp',
                ],
                onElegir: () => _contratar(context, 'Básico'),
              ),
              const SizedBox(height: 12),
              _TarjetaPlan(
                nombre: 'Pro',
                precio: 'S/ 59',
                periodo: '/mes',
                destacado: true,
                esActual: planActual == 'pro',
                funciones: const [
                  'Todo lo del plan Básico',
                  'Funciona online y offline (sigue vendiendo sin internet)',
                  'Sincronización en la nube entre dispositivos',
                  'Asistente IA de ventas y reportes avanzados',
                  'Detección antifraude Yape/Plin',
                ],
                onElegir: () => _contratar(context, 'Pro'),
              ),
              const SizedBox(height: 12),
              _TarjetaPlan(
                nombre: 'Negocio',
                precio: 'S/ 99',
                periodo: '/mes',
                destacado: false,
                esActual: planActual == 'negocio',
                funciones: const [
                  'Todo lo del plan Pro',
                  'Multi-sucursal / varios puntos de venta',
                  'Panel de administración y licencias',
                  'Soporte prioritario',
                ],
                onElegir: () => _contratar(context, 'Negocio'),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.chat_rounded, size: 16, color: cs.primary),
                  const SizedBox(width: 6),
                  Text(
                    'WhatsApp renovaciones: $kWhatsAppMostrar',
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TarjetaPlan extends StatelessWidget {
  const _TarjetaPlan({
    required this.nombre,
    required this.precio,
    required this.periodo,
    required this.funciones,
    required this.onElegir,
    this.destacado = false,
    this.esActual = false,
  });

  final String nombre;
  final String precio;
  final String periodo;
  final List<String> funciones;
  final VoidCallback onElegir;
  final bool destacado;
  final bool esActual;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final borde = destacado ? cs.primary : cs.outlineVariant;
    return Container(
      decoration: BoxDecoration(
        color: destacado
            ? cs.primary.withValues(alpha: 0.07)
            : cs.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borde, width: destacado ? 1.6 : 1),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                nombre,
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (destacado) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'RECOMENDADO',
                    style: TextStyle(
                      color: cs.onPrimary,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              if (esActual)
                Text(
                  'Plan actual',
                  style: TextStyle(
                    color: cs.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                precio,
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 3, left: 4),
                child: Text(
                  periodo,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final f in funciones)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 17,
                    color: destacado ? cs.primary : const Color(0xFF2E9E6B),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      f,
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: FilledButton(
              onPressed: esActual ? null : onElegir,
              style: FilledButton.styleFrom(
                backgroundColor: destacado ? cs.primary : null,
              ),
              child: Text(esActual ? 'Activo' : 'Elegir $nombre'),
            ),
          ),
        ],
      ),
    );
  }
}
