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

/// Segmentos primarios del método de pago (M3 recomienda 2–5).
const List<String> _metodosPrimarios = [
  'efectivo',
  'yape',
  'plin',
  'fiado',
];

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

  const SegmentedPago({
    super.key,
    required this.metodo,
    required this.onChanged,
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
    final esPrimario = _metodosPrimarios.contains(metodo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Control segmentado propio (Paso 20): segmentos de ancho
        // EXACTO e igual (Expanded), alto fijo 52 y etiquetas con
        // ellipsis. El SegmentedButton stock recorta textos en
        // segmentos angostos según el método elegido (issue oficial
        // flutter/flutter #126905): este diseño es determinista.
        Container(
          height: 52,
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0x33FFFFFF)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Row(
              children: [
                for (var i = 0; i < _segmentos.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: 1,
                      height: 32,
                      color: const Color(0x1FFFFFFF),
                    ),
                  Expanded(
                    child: _SegmentoPagoItem(
                      label: _segmentos.values.elementAt(i).$2,
                      icon: _segmentos.values.elementAt(i).$1,
                      seleccionado: esPrimario &&
                          metodo == _segmentos.keys.elementAt(i),
                      onTap: () =>
                          onChanged(_segmentos.keys.elementAt(i)),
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
            color: AppTheme.surfaceContainerHigh,
            initialValue: esPrimario ? null : metodo,
            onSelected: onChanged,
            itemBuilder: (context) => [
              for (final m in _otros)
                PopupMenuItem<String>(
                  value: m,
                  child: Text(etiquetaMetodoCorta(m)),
                ),
            ],
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: esPrimario
                    ? AppTheme.surfaceContainerHigh
                    : AppTheme.accentGreen.withValues(alpha: 0.16),
                border: Border.all(
                  color: esPrimario
                      ? const Color(0x33FFFFFF)
                      : AppTheme.borderEmerald,
                ),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: esPrimario
                        ? AppTheme.darkTextSecondary
                        : AppTheme.accentGreen,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    esPrimario
                        ? 'Más métodos'
                        : etiquetaMetodoCorta(metodo),
                    style: TextStyle(
                      color: esPrimario
                          ? AppTheme.darkTextSecondary
                          : AppTheme.accentGreen,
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
    final fg =
        seleccionado ? AppTheme.onPrimaryDark : AppTheme.darkText;
    return Semantics(
      selected: seleccionado,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 46,
          margin: const EdgeInsets.all(3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: seleccionado
                ? AppTheme.accentGreen
                : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 13,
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
