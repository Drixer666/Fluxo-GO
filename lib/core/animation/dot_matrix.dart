import 'package:material_ui/material_ui.dart';

/// Acento dot-matrix para el ritmo editorial de Fluxo GO.
///
/// Separador de puntos (folio, totales, etiquetas clave) dibujado con
/// [CustomPaint] estático: se pinta una vez, sin costo por frame. Más
/// ligero y pixel-preciso que un Row de widgets.
class DotMatrixDivider extends StatelessWidget {
  final Color color;
  final double dotRadius;
  final double spacing;
  final double height;

  const DotMatrixDivider({
    super.key,
    this.color = const Color(0x4D00FF9D),
    this.dotRadius = 1.2,
    this.spacing = 8.0,
    this.height = 6.0,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _DotLinePainter(
          color: color,
          radius: dotRadius,
          spacing: spacing,
        ),
      ),
    );
  }
}

class _DotLinePainter extends CustomPainter {
  final Color color;
  final double radius;
  final double spacing;

  const _DotLinePainter({
    required this.color,
    required this.radius,
    required this.spacing,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final cy = size.height / 2;
    for (double x = spacing / 2; x < size.width; x += spacing) {
      canvas.drawCircle(Offset(x, cy), radius, paint);
    }
  }

  @override
  bool shouldRepaint(_DotLinePainter old) =>
      old.color != color || old.radius != radius || old.spacing != spacing;
}
