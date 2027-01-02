import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fluxo_go/core/widgets/sin_composicion_formatter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/settings/domain/entities/negocio_config.dart';

/// Formulario reutilizable de datos del negocio (Fase 1): onboarding de
/// primera vez y tarjeta editable en Ajustes.
///
/// Persiste vía el callback [onGuardar] (quien escribe en Drift con
/// `NegocioConfigDatasource`); el logo elegido se copia a almacenamiento
/// interno de la app y la ruta viaja en la configuración.
class NegocioConfigForm extends StatefulWidget {
  const NegocioConfigForm({
    super.key,
    required this.initial,
    required this.onGuardar,
    this.onOmitir,
    this.guardarLabel = 'Guardar',
  });

  /// Valores actuales (edición) o por defecto (onboarding).
  final NegocioConfig initial;

  final Future<void> Function(NegocioConfig config) onGuardar;

  /// Si se provee, muestra el botón secundario "Omitir por ahora".
  final Future<void> Function()? onOmitir;

  final String guardarLabel;

  @override
  State<NegocioConfigForm> createState() => _NegocioConfigFormState();
}

/// Presets de moneda: (código, símbolo, etiqueta).
const List<(String, String, String)> _presetsMoneda = [
  ('PEN', 'S/', 'S/ · Sol peruano'),
  ('USD', '\$', 'US\$ · Dólar'),
  ('MXN', '\$', 'MX\$ · Peso mexicano'),
  ('PERSONALIZADA', '', 'Personalizada…'),
];

class _NegocioConfigFormState extends State<NegocioConfigForm> {
  late final TextEditingController _nombreCtrl;
  late final TextEditingController _telefonoCtrl;
  late final TextEditingController _nombreUsuarioCtrl;
  late final TextEditingController _simboloCtrl;
  late String _monedaSel;
  String? _logoRuta;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _nombreCtrl = TextEditingController(text: widget.initial.nombre);
    _telefonoCtrl = TextEditingController(text: widget.initial.telefono);
    _nombreUsuarioCtrl = TextEditingController(
      text: widget.initial.nombreUsuario,
    );
    final conocida = _presetsMoneda.any(
      (m) => m.$1 == widget.initial.codigoMoneda,
    );
    _monedaSel = conocida ? widget.initial.codigoMoneda : 'PERSONALIZADA';
    _simboloCtrl = TextEditingController(
      text: conocida ? '' : widget.initial.simboloMoneda,
    );
    _logoRuta = widget.initial.logoRuta;
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _telefonoCtrl.dispose();
    _nombreUsuarioCtrl.dispose();
    _simboloCtrl.dispose();
    super.dispose();
  }

  (String codigo, String simbolo) _monedaActual() {
    for (final (codigo, simbolo, _) in _presetsMoneda) {
      if (codigo == _monedaSel) {
        if (codigo == 'PERSONALIZADA') {
          final libre = _simboloCtrl.text.trim();
          return (codigo, libre.isEmpty ? 'S/' : libre);
        }
        return (codigo, simbolo);
      }
    }
    return ('PEN', 'S/');
  }

  Future<void> _elegirLogo() async {
    final pick = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
    );
    final origen = pick?.files.single.path;
    if (origen == null || !mounted) return;
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docs.path, 'negocio'));
      await dir.create(recursive: true);
      final ext = p.extension(origen).isEmpty ? '.png' : p.extension(origen);
      final destino = File(
        p.join(dir.path, 'logo_${DateTime.now().millisecondsSinceEpoch}$ext'),
      );
      await File(origen).copy(destino.path);
      if (!mounted) return;
      setState(() => _logoRuta = destino.path);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo copiar el logo.')),
      );
    }
  }

  Future<void> _guardar() async {
    if (_ocupado) return;
    final nombre = _nombreCtrl.text.trim();
    if (nombre.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe el nombre de tu negocio.')),
      );
      return;
    }
    final (codigo, simbolo) = _monedaActual();
    setState(() => _ocupado = true);
    try {
      await widget.onGuardar(
        NegocioConfig(
          nombre: nombre,
          simboloMoneda: simbolo,
          codigoMoneda: codigo,
          telefono: _telefonoCtrl.text.trim(),
          nombreUsuario: _nombreUsuarioCtrl.text.trim(),
          logoRuta: _logoRuta,
          configurada: true,
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Datos del negocio guardados.')),
      );
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _omitir() async {
    if (_ocupado || widget.onOmitir == null) return;
    setState(() => _ocupado = true);
    try {
      await widget.onOmitir!();
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  InputDecoration _decoracion(String etiqueta, IconData icono) {
    return InputDecoration(
      labelText: etiqueta,
      labelStyle: const TextStyle(color: Colors.white54, fontSize: 12),
      prefixIcon: Icon(icono, color: Colors.white38, size: 20),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.06),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final logoExiste = _logoRuta != null && File(_logoRuta!).existsSync();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Logo opcional
        Row(
          children: [
            if (logoExiste)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  File(_logoRuta!),
                  width: 52,
                  height: 52,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  color: Colors.white38,
                ),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _ocupado ? null : _elegirLogo,
                icon: const Icon(Icons.image_rounded, size: 18),
                label: Text(
                  logoExiste ? 'Cambiar logo' : 'Elegir logo (opcional)',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _nombreCtrl,
          inputFormatters: const [SinComposicionFormatter()],
          enabled: !_ocupado,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          keyboardType: TextInputType.visiblePassword,
          textInputAction: TextInputAction.next,
          style: const TextStyle(color: Colors.white, fontSize: 15),
          decoration: _decoracion('Nombre del negocio', Icons.store_rounded),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _monedaSel,
          dropdownColor: cs.surface,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _decoracion('Moneda', Icons.attach_money_rounded),
          items: [
            for (final (codigo, _, etiqueta) in _presetsMoneda)
              DropdownMenuItem<String>(value: codigo, child: Text(etiqueta)),
          ],
          onChanged: _ocupado
              ? null
              : (v) {
                  if (v != null) setState(() => _monedaSel = v);
                },
        ),
        if (_monedaSel == 'PERSONALIZADA') ...[
          const SizedBox(height: 12),
          TextField(
            controller: _simboloCtrl,
            inputFormatters: const [SinComposicionFormatter()],
            enabled: !_ocupado,
            maxLength: 4,
            style: const TextStyle(color: Colors.white, fontSize: 15),
            decoration: _decoracion(
              'Símbolo personalizado',
              Icons.text_fields_rounded,
            ).copyWith(counterText: ''),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _telefonoCtrl,
          inputFormatters: const [SinComposicionFormatter()],
          enabled: !_ocupado,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          style: const TextStyle(color: Colors.white, fontSize: 15),
          decoration: _decoracion('Teléfono (opcional)', Icons.phone_rounded),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _nombreUsuarioCtrl,
          inputFormatters: const [SinComposicionFormatter()],
          enabled: !_ocupado,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          keyboardType: TextInputType.visiblePassword,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          style: const TextStyle(color: Colors.white, fontSize: 15),
          decoration: _decoracion(
            'Cómo quieres que te llame FluxoGO',
            Icons.person_rounded,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 46,
          child: FilledButton.icon(
            onPressed: _ocupado ? null : _guardar,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.accentGreen,
              foregroundColor: Colors.black,
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            icon: _ocupado
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : const Icon(Icons.check_rounded, size: 20),
            label: Text(widget.guardarLabel),
          ),
        ),
        if (widget.onOmitir != null) ...[
          const SizedBox(height: 4),
          TextButton(
            onPressed: _ocupado ? null : _omitir,
            child: const Text('Omitir por ahora'),
          ),
        ],
      ],
    );
  }
}
