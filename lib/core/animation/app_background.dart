import 'package:material_ui/material_ui.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';

/// Fondo de las pantallas (Paso 17 — corrección del Paso 16).
///
/// **Bug corregido:** la versión anterior era un `DecoratedBox` cuyo
/// hijo era un `Stack` con solo hijos posicionados y sin
/// `SizedBox.expand`: en restricciones holgadas el Stack colapsa a
/// tamaño cero y el fondo nunca se pintaba (el andamiaje oscuro del
/// tema lo enmascaraba). Ahora la raíz es `SizedBox.expand` +
/// `Stack(fit: StackFit.expand)`: el fondo ocupa siempre toda la
/// pantalla, como exige el contrato de un fondo de página.
///
/// Capas (estáticas, un solo paint, sin blur ni tickers):
/// 1. Degradado vertical tonal esmeralda/pizarra sobre obsidiana.
/// 2. Dos resplandores radiales estáticos en esquinas opuestas.
/// 3. Rejilla de puntos estática muy sutil (dot-matrix editorial).
class AppBackground extends StatelessWidget {
  const AppBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return const RepaintBoundary(
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF14301F),
                    AppTheme.surfaceDim,
                    Color(0xFF0A1410),
                  ],
                  stops: [0.0, 0.45, 1.0],
                ),
              ),
            ),
            Positioned(
              top: -150,
              left: -100,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Color(0x4000FF9D),
                      Color(0x0000FF9D),
                    ],
                  ),
                ),
                child: SizedBox(width: 360, height: 360),
              ),
            ),
            Positioned(
              bottom: -170,
              right: -110,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Color(0x2600F2FF),
                      Color(0x0000F2FF),
                    ],
                  ),
                ),
                child: SizedBox(width: 380, height: 380),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(painter: _DotGridPainter()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rejilla de puntos estática: lattice determinista, se pinta una vez.
class _DotGridPainter extends CustomPainter {
  static const double _step = 26.0;
  static const double _radius = 1.0;
  static const Color _color = Color(0x1400FF9D);

  const _DotGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = _color;
    for (double x = _step / 2; x < size.width; x += _step) {
      for (double y = _step / 2; y < size.height; y += _step) {
        canvas.drawCircle(Offset(x, y), _radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
