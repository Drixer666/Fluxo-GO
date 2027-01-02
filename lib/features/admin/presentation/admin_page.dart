import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fluxo_go/features/admin/data/admin_repository.dart';

const String _kWhatsAppAdmin = '51983741381';

/// Entrada que solo aparece si el usuario autenticado es administrador.
/// Se coloca en la pantalla de cuenta.
class AdminEntry extends StatefulWidget {
  const AdminEntry({super.key});

  @override
  State<AdminEntry> createState() => _AdminEntryState();
}

class _AdminEntryState extends State<AdminEntry> {
  final _repo = AdminRepository();
  bool? _esAdmin;

  @override
  void initState() {
    super.initState();
    _repo.esAdmin().then((v) {
      if (mounted) setState(() => _esAdmin = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_esAdmin != true) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const AdminPage())),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.primaryContainer.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: cs.primary.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.admin_panel_settings_rounded,
                color: cs.primary,
                size: 26,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Panel de administración',
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Licencias, renovaciones y negocios',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: cs.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final _repo = AdminRepository();
  List<LicenciaAdmin> _todas = const [];
  AdminResumen _resumen = const AdminResumen(
    activos: 0,
    enGracia: 0,
    vencidos: 0,
    ingresosMes: 0,
  );
  String _filtro = 'todos';
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final results = await Future.wait([_repo.listar(), _repo.resumen()]);
      if (!mounted) return;
      setState(() {
        _todas = results[0] as List<LicenciaAdmin>;
        _resumen = results[1] as AdminResumen;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _cargando = false;
      });
    }
  }

  List<LicenciaAdmin> get _visibles {
    switch (_filtro) {
      case 'porVencer':
        return _todas
            .where(
              (l) =>
                  l.estado == 'activa' &&
                  (l.diasParaVencer ?? 99) <= 3 &&
                  (l.diasParaVencer ?? -1) >= 0,
            )
            .toList();
      case 'gracia':
        return _todas.where((l) => l.estado == 'gracia').toList();
      case 'vencidas':
        return _todas.where((l) => l.estado == 'vencida').toList();
      default:
        return _todas;
    }
  }

  Future<void> _renovar(LicenciaAdmin l, int meses) async {
    try {
      await _repo.renovar(l.id, meses);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${l.negocio}: renovado $meses mes(es).')),
        );
      }
      await _cargar();
    } catch (e) {
      _errorDialog('No se pudo renovar: $e');
    }
  }

  Future<void> _suspender(LicenciaAdmin l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Suspender licencia'),
        content: Text(
          '¿Suspender ${l.negocio}? La app quedará en solo lectura de inmediato.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Suspender'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.suspender(l.id);
      await _cargar();
    } catch (e) {
      _errorDialog('No se pudo suspender: $e');
    }
  }

  Future<void> _cambiarPlan(LicenciaAdmin l) async {
    const planes = ['basico', 'pro', 'negocio'];
    String plan = l.plan;
    final dispCtrl = TextEditingController(text: '${l.maxDispositivos}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Plan de ${l.negocio}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: plan,
                decoration: const InputDecoration(labelText: 'Plan'),
                items: planes
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(switch (p) {
                          'basico' => 'Básico',
                          'pro' => 'Pro',
                          _ => 'Negocio',
                        }),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setS(() => plan = v ?? plan),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dispCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Máx. dispositivos',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final disp = int.tryParse(dispCtrl.text.trim()) ?? l.maxDispositivos;
    try {
      await _repo.cambiarPlan(l.id, plan, disp);
      await _cargar();
    } catch (e) {
      _errorDialog('No se pudo cambiar el plan: $e');
    }
  }

  void _whatsApp(LicenciaAdmin l) {
    final msg = Uri.encodeComponent(
      'Hola ${l.negocio}, desde FluxoGO te escribimos sobre tu licencia '
      '${l.planEtiqueta} (vence ${_fmt(l.pagadoHasta)}).',
    );
    final uri = 'https://wa.me/$_kWhatsAppAdmin?text=$msg';
    Clipboard.setData(ClipboardData(text: uri));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Enlace de WhatsApp copiado. Pégalo en el navegador o en el chat.',
        ),
      ),
    );
  }

  Future<void> _crearNegocio() async {
    final emailCtrl = TextEditingController();
    final negocioCtrl = TextEditingController();
    String plan = 'basico';
    int meses = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Nuevo negocio'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Correo registrado *',
                  ),
                ),
                TextField(
                  controller: negocioCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del negocio *',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: plan,
                  decoration: const InputDecoration(labelText: 'Plan'),
                  items: const [
                    DropdownMenuItem(value: 'basico', child: Text('Básico')),
                    DropdownMenuItem(value: 'pro', child: Text('Pro')),
                    DropdownMenuItem(value: 'negocio', child: Text('Negocio')),
                  ],
                  onChanged: (v) => setS(() => plan = v ?? plan),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: meses,
                  decoration: const InputDecoration(labelText: 'Meses'),
                  items: const [1, 3, 6, 12]
                      .map((m) => DropdownMenuItem(value: m, child: Text('$m')))
                      .toList(),
                  onChanged: (v) => setS(() => meses = v ?? 1),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Crear'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (emailCtrl.text.trim().isEmpty || negocioCtrl.text.trim().isEmpty) {
      _errorDialog('Correo y negocio son obligatorios.');
      return;
    }
    try {
      await _repo.crear(
        email: emailCtrl.text,
        negocio: negocioCtrl.text,
        plan: plan,
        meses: meses,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Licencia creada.')));
      }
      await _cargar();
    } catch (e) {
      _errorDialog('No se pudo crear: $e');
    }
  }

  void _errorDialog(String msg) {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Atención'),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  String _fmt(DateTime? f) => f == null
      ? '—'
      : '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}';

  Color _colorEstado(String e, ColorScheme cs) => switch (e) {
    'activa' => const Color(0xFF2E9E6B),
    'gracia' => const Color(0xFFB26A00),
    'vencida' => cs.error,
    _ => cs.outline,
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final visibles = _visibles;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Administración'),
        actions: [
          IconButton(
            onPressed: _cargar,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Recargar',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _crearNegocio,
        icon: const Icon(Icons.add_business_rounded),
        label: const Text('Nuevo'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'No se pudo cargar el panel',
                      style: TextStyle(
                        color: cs.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _cargar,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
                children: [
                  Row(
                    children: [
                      _Metric(
                        'Activos',
                        '${_resumen.activos}',
                        const Color(0xFF2E9E6B),
                      ),
                      const SizedBox(width: 8),
                      _Metric(
                        'Gracia',
                        '${_resumen.enGracia}',
                        const Color(0xFFB26A00),
                      ),
                      const SizedBox(width: 8),
                      _Metric('Vencidos', '${_resumen.vencidos}', cs.error),
                      const SizedBox(width: 8),
                      _Metric(
                        'Ingresos mes',
                        'S/ ${_resumen.ingresosMes.toStringAsFixed(0)}',
                        cs.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (id, txt) in const [
                        ('todos', 'Todos'),
                        ('porVencer', 'Vencen ≤3d'),
                        ('gracia', 'Gracia'),
                        ('vencidas', 'Vencidos'),
                      ])
                        ChoiceChip(
                          label: Text(txt),
                          selected: _filtro == id,
                          onSelected: (_) => setState(() => _filtro = id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (visibles.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Center(
                        child: Text(
                          'Sin negocios en este filtro.',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      ),
                    ),
                  for (final l in visibles)
                    _LicenciaCard(
                      l: l,
                      fecha: _fmt(l.pagadoHasta),
                      colorEstado: _colorEstado(l.estado, cs),
                      onRenovar1: () => _renovar(l, 1),
                      onRenovar12: () => _renovar(l, 12),
                      onPlan: () => _cambiarPlan(l),
                      onWhatsApp: () => _whatsApp(l),
                      onSuspender: () => _suspender(l),
                    ),
                ],
              ),
            ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LicenciaCard extends StatelessWidget {
  const _LicenciaCard({
    required this.l,
    required this.fecha,
    required this.colorEstado,
    required this.onRenovar1,
    required this.onRenovar12,
    required this.onPlan,
    required this.onWhatsApp,
    required this.onSuspender,
  });

  final LicenciaAdmin l;
  final String fecha;
  final Color colorEstado;
  final VoidCallback onRenovar1;
  final VoidCallback onRenovar12;
  final VoidCallback onPlan;
  final VoidCallback onWhatsApp;
  final VoidCallback onSuspender;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l.negocio,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colorEstado.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  switch (l.estado) {
                    'activa' => 'Activa',
                    'gracia' => 'Gracia',
                    _ => 'Vencida',
                  },
                  style: TextStyle(
                    color: colorEstado,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${l.planEtiqueta} · ${l.maxDispositivos} disp · vence $fecha',
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
          ),
          if ((l.diasParaVencer ?? 99) >= 0 && l.estado == 'activa')
            Text(
              'En ${l.diasParaVencer} día(s)',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11.5),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _Boton(label: '+1 mes', onTap: onRenovar1),
              _Boton(label: '+12 meses', onTap: onRenovar12),
              _Boton(label: 'Plan', onTap: onPlan),
              _Boton(
                label: 'WhatsApp',
                icon: Icons.chat_rounded,
                onTap: onWhatsApp,
              ),
              _Boton(
                label: 'Suspender',
                icon: Icons.block_rounded,
                peligro: true,
                onTap: onSuspender,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Boton extends StatelessWidget {
  const _Boton({
    required this.label,
    required this.onTap,
    this.icon,
    this.peligro = false,
  });
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool peligro;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = peligro ? cs.error : cs.primary;
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon ?? Icons.add_rounded, size: 15),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      style: OutlinedButton.styleFrom(
        foregroundColor: c,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
