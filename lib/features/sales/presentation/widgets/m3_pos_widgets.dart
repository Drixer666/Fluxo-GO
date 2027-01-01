import 'package:material_ui/material_ui.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';

/// Componentes Material 3 del punto de venta (Paso 16).
///
/// Wrappers finos sobre widgets estándar de Flutter 3.27
/// ([SegmentedButton], [ActionChip], [FilledButton]) e iconos
/// Material abiertos (`Icons.*`). Sin dependencias nuevas: el paquete
/// oficial `material_3_expressive` exige Flutter ≥3.47 (incompatible
/// con este proyecto) y `expressive_ui_kit` no se verificó localmente,
/// por lo que se usa la librería Material incluida en el SDK.

/// Etiqueta legible de un método (sentence case M3).
String etiquetaMetodoCorta(String codigo) {
  switch (codigo) {
    case 'efectivo':
      return 'Efectivo';
    case 'yape':
      return 'Yape';
    case 'plin':
      return 'Plin';
    case 'tarjeta':
      return 'Tarjeta';
    case 'transferencia':
      return 'Transferencia';
    case 'fiado':
      return 'Fiado';
    case 'mixto':
      return 'Mixto';
    default:
      return codigo;
  }
}

/// Selector de método de pago: segmentado de 4 métodos frecuentes +
/// menú «Más métodos» para tarjeta / transferencia / mixto.
/// No elimina ninguna función existente.
class SegmentedPago extends StatelessWidget {
  final String metodo;
  final ValueChanged<String> onChanged;

  /// Medios configurables activos (código, nombre) desde Ajustes
  /// (Fase 2). Si es null/vacío se usan los segmentos clásicos.
  final List<(String, String)>? metodosActivos;

  const SegmentedPago({
    super.key,
    required this.metodo,
    required this.onChanged,
    this.metodosActivos,
  });

  static const _segmentos = <String, (IconData, String)>{
    'efectivo': (Icons.payments_outlined, 'Efectivo'),
    'yape': (Icons.qr_code_2_outlined, 'Yape'),
    'plin': (Icons.bolt_outlined, 'Plin'),
    'fiado': (Icons.receipt_long_outlined, 'Fiado'),
  };

  static const _otros = <String>['tarjeta', 'transferencia', 'mixto'];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Segmentos dinámicos desde los medios configurables (Fase 2):
    // primarios = efectivo/yape/plin si están activos (+ fiado fijo);
    // el resto va al menú «Más». Sin datos configurados: clásicos.
    IconData iconoDe(String codigo) {
      switch (codigo) {
        case 'efectivo':
          return Icons.payments_outlined;
        case 'yape':
          return Icons.qr_code_2_outlined;
        case 'plin':
          return Icons.bolt_outlined;
        case 'fiado':
          return Icons.receipt_long_outlined;
        case 'tarjeta':
          return Icons.credit_card_rounded;
        case 'transferencia':
          return Icons.swap_horiz_rounded;
        default:
          return Icons.payments_outlined;
      }
    }

    final Map<String, (IconData, String)> segmentos;
    final List<String> otros;
    final Map<String, String> etiquetas = {
      for (final (cod, nom) in metodosActivos ?? const <(String, String)>[])
        cod: nom,
    };
    if (metodosActivos == null || metodosActivos!.isEmpty) {
      segmentos = _segmentos;
      otros = _otros;
    } else {
      final porCodigo = {for (final m in metodosActivos!) m.$1: m};
      final primarios = <String, (IconData, String)>{};
      for (final cod in const ['efectivo', 'yape', 'plin']) {
        final m = porCodigo[cod];
        if (m != null) primarios[cod] = (iconoDe(cod), m.$2);
      }
      primarios['fiado'] = (Icons.receipt_long_outlined, 'Fiado');
      if (primarios.length == 1) {
        for (final m in metodosActivos!) {
          if (primarios.length >= 4) break;
          primarios[m.$1] = (iconoDe(m.$1), m.$2);
        }
      }
      segmentos = primarios;
      otros = [
        for (final m in metodosActivos!)
          if (!primarios.containsKey(m.$1)) m.$1,
        'mixto',
      ];
    }
    final esPrimario = segmentos.containsKey(metodo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 52,
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cs.outlineVariant, width: 1.2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Row(
              children: [
                for (var i = 0; i < segmentos.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: 1,
                      height: 30,
                      color: cs.outlineVariant,
                    ),
                  Expanded(
                    child: _SegmentoPagoItem(
                      label: segmentos.values.elementAt(i).$2,
                      icon: segmentos.values.elementAt(i).$1,
                      seleccionado: esPrimario &&
                          metodo == segmentos.keys.elementAt(i),
                      onTap: () =>
                          onChanged(segmentos.keys.elementAt(i)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: PopupMenuButton<String>(
            tooltip: 'Más métodos de pago',
            color: cs.surfaceContainerHigh,
            initialValue: esPrimario ? null : metodo,
            onSelected: onChanged,
            itemBuilder: (context) => [
              for (final m in otros)
                PopupMenuItem<String>(
                  value: m,
                  child: Text(etiquetas[m] ?? etiquetaMetodoCorta(m)),
                ),
            ],
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: esPrimario
                    ? cs.surfaceContainerHigh
                    : cs.primary.withValues(alpha: 0.14),
                border: Border.all(
                  color: esPrimario ? cs.outlineVariant : cs.primary,
                ),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: esPrimario ? cs.onSurfaceVariant : cs.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    esPrimario
                        ? 'Más métodos'
                        : etiquetaMetodoCorta(metodo),
                    style: TextStyle(
                      color: esPrimario ? cs.onSurfaceVariant : cs.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Chips de montos rápidos para efectivo (patrón POS probado):
/// Exacto limpia el campo (= monto exacto, comportamiento existente).
class QuickAmountChips extends StatelessWidget {
  final VoidCallback onExacto;
  final ValueChanged<double> onAmount;

  const QuickAmountChips({
    super.key,
    required this.onExacto,
    required this.onAmount,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, VoidCallback onPressed) {
      return ActionChip(
        label: Text(label),
        backgroundColor: AppTheme.surfaceContainerHigh,
        labelStyle: const TextStyle(
          color: AppTheme.darkText,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ).merge(AppTheme.money),
        side: const BorderSide(color: Color(0x33FFFFFF)),
        onPressed: onPressed,
      );
    }

    return Wrap(
      spacing: 8,
      children: [
        chip('Exacto', onExacto),
        chip('S/ 10', () => onAmount(10)),
        chip('S/ 20', () => onAmount(20)),
        chip('S/ 50', () => onAmount(50)),
        chip('S/ 100', () => onAmount(100)),
      ],
    );
  }
}

/// Hoja inferior del FAB «+»: agregar manual, escanear o catálogo.
Future<void> showQuickAddSheet(
  BuildContext context, {
  required VoidCallback onManual,
  required VoidCallback onScan,
  required VoidCallback onCatalog,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppTheme.surfaceContainer,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.edit_note_rounded,
                color: AppTheme.accentGreen),
            title: const Text('Agregar manual'),
            subtitle: const Text('Producto por ID, nombre y precio'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              onManual();
            },
          ),
          ListTile(
            leading: const Icon(Icons.qr_code_scanner_rounded,
                color: AppTheme.accentCyan),
            title: const Text('Escáner de cámara'),
            subtitle: const Text('Apunta al código de barras'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              onScan();
            },
          ),
          ListTile(
            leading: const Icon(Icons.menu_book_rounded,
                color: AppTheme.accentCyan),
            title: const Text('Catálogo'),
            subtitle: const Text('Ver y editar productos'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              onCatalog();
            },
          ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
}

/// Un segmento del control de pago: píldora esmeralda cuando está
/// seleccionado, área de toque completa del segmento (52 dp).
class _SegmentoPagoItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool seleccionado;
  final VoidCallback onTap;

  const _SegmentoPagoItem({
    required this.label,
    required this.icon,
    required this.seleccionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = seleccionado ? cs.onPrimary : cs.onSurface;
    return Semantics(
      selected: seleccionado,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 44,
          margin: const EdgeInsets.all(3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: seleccionado ? cs.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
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
