import 'package:material_ui/material_ui.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';

/// Fondo editorial cálido (sin brillos neón ni blur pesado).
/// Se adapta automáticamente a **Día (Papel & Tinta)** y
/// **Noche (Grafito & Cobre)** en un solo paint estático.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: isDark ? AppTheme.surfaceDim : AppTheme.dayCanvas,
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _EditorialDotPainter(isDark: isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Trama de puntos editorial muy sutil tipo papel de contabilidad.
class _EditorialDotPainter extends CustomPainter {
  final bool isDark;
  static const double _step = 24.0;
  static const double _radius = 0.85;

  const _EditorialDotPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = isDark
          ? const Color(0x12F7F1E6)
          : const Color(0x101B1714);
    for (double x = _step / 2; x < size.width; x += _step) {
      for (double y = _step / 2; y < size.height; y += _step) {
        canvas.drawCircle(Offset(x, y), _radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EditorialDotPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
