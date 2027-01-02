import 'package:material_ui/material_ui.dart';

import 'package:fluxo_go/features/voice/pago_voz_service.dart';

/// Tarjeta de ajustes del aviso por voz (§7): activar, decir nombre,
/// volumen y botón de prueba. Persiste en SharedPreferences vía el servicio.
class VozAjustesCard extends StatefulWidget {
  const VozAjustesCard({super.key});

  @override
  State<VozAjustesCard> createState() => _VozAjustesCardState();
}

class _VozAjustesCardState extends State<VozAjustesCard> {
  final _voz = PagoVozService.instance;
  late VozAjustes _a;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _voz.init().then((_) {
      if (mounted) {
        setState(() {
          _a = _voz.ajustes;
          _cargando = false;
        });
      }
    });
  }

  Future<void> _actualizar(VozAjustes n) async {
    setState(() => _a = n);
    await _voz.actualizar(n);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_cargando) {
      return Container(
        height: 90,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(strokeWidth: 2.4),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.record_voice_over_rounded,
                color: cs.primary,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Aviso por voz de pagos',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Switch(
                value: _a.activada,
                onChanged: (v) => _actualizar(_a.copyWith(activada: v)),
              ),
            ],
          ),
          Text(
            'Anuncia en voz alta los pagos Yape/Plin detectados.',
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: _a.decirNombre,
            title: const Text(
              'Decir nombre del cliente',
              style: TextStyle(fontSize: 13.5),
            ),
            onChanged: _a.activada
                ? (v) => _actualizar(_a.copyWith(decirNombre: v))
                : null,
          ),
          Row(
            children: [
              Icon(
                Icons.volume_down_rounded,
                size: 20,
                color: cs.onSurfaceVariant,
              ),
              Expanded(
                child: Slider(
                  value: _a.volumen.clamp(0.0, 1.0),
                  onChanged: _a.activada
                      ? (v) => _actualizar(_a.copyWith(volumen: v))
                      : null,
                ),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '${(_a.volumen * 100).round()}%',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: _a.activada ? () => _voz.probar() : null,
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Probar voz'),
            ),
          ),
        ],
      ),
    );
  }
}
