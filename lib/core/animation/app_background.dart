import 'package:flutter/material.dart';
import 'motion_prefs.dart';

/// Fondo sutil en movimiento para las páginas de Fluxo GO.
///
/// Capas (pensadas para Android de gama media — Moto G53 5G):
/// 1. Gradiente base oscuro esmeralda/cian (estático, un solo paint).
/// 2. Rejilla de puntos estática ([_DotGridPainter]: se pinta una
///    vez, `shouldRepaint` solo si cambia el color).
/// 3. Dos glows radiales que derivan lentamente (18 s, ida y vuelta):
///    animación por [AnimatedBuilder] sobre [Align] — subtree mínimo,
///    sin blur ni BackdropFilter en cascada.
///
/// Todo va dentro de un [RepaintBoundary]: el repaint queda aislado
/// del contenido de la página.
///
/// **Reducir movimiento**: si el sistema desactiva animaciones
/// (`MediaQuery.disableAnimations`) o el interruptor in-app
/// ([MotionPrefs]) está activo, se renderiza un frame estático (el
/// Ticker se detiene; costo cero). [TickerMode] pausa el Ticker
/// cuando la ruta queda cubierta por otra opaca.
class AppBackground extends StatefulWidget {
  const AppBackground({super.key});

  @override
  State<AppBackground> createState() => _AppBackgroundState();
}

class _AppBackgroundState extends State<AppBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    MotionPrefs.notifier.addListener(_onMotionPrefChanged);
    // La preferencia de movimiento se aplica en didChangeDependencies
    // (lugar canónico para leer heredados como MediaQuery; corre justo
    // después de initState y antes del primer build).
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applyMotionPreference();
  }

  @override
  void dispose() {
    MotionPrefs.notifier.removeListener(_onMotionPrefChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onMotionPrefChanged() {
    if (mounted) _applyMotionPreference();
  }

  bool _reduceMotion() {
    final mq = MediaQuery.maybeOf(context);
    final systemReduce = mq?.disableAnimations ?? false;
    return systemReduce || MotionPrefs.reduceMotion;
  }

  void _applyMotionPreference() {
    if (_reduceMotion()) {
      if (_controller.isAnimating) _controller.stop();
      if (_controller.value != 0) _controller.value = 0;
    } else {
      if (!_controller.isAnimating) _controller.repeat(reverse: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Gradiente base estático (paleta existente del proyecto).
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF06110C),
                    Color(0xFF0A0A0C),
                    Color(0xFF06161A),
                  ],
                ),
              ),
            ),

            // 2. Rejilla de puntos estática (dot-matrix editorial).
            const Positioned.fill(
              child: CustomPaint(painter: _DotGridPainter()),
            ),

            // 3. Glows radiales en deriva lenta (compositor-friendly).
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => Align(
                  alignment: Alignment.lerp(
                    const Alignment(-0.85, -0.9),
                    const Alignment(-0.45, -0.55),
                    _controller.value,
                  )!,
                  child: child,
                ),
                child: const _GlowBlob(
                  color: Color(0x4D00FF9D), // esmeralda
                  size: 300,
                ),
              ),
            ),
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => Align(
                  alignment: Alignment.lerp(
                    const Alignment(0.9, 0.95),
                    const Alignment(0.5, 0.55),
                    _controller.value,
                  )!,
                  child: child,
                ),
                child: const _GlowBlob(
                  color: Color(0x3300F2FF), // cian
                  size: 320,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Blob radial reutilizable (child estático del AnimatedBuilder:
/// solo cambia el Align, el Container se reutiliza).
class _GlowBlob extends StatelessWidget {
  final Color color;
  final double size;

  const _GlowBlob({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

/// Rejilla de puntos estática: lattice determinista, sin costo por
/// frame (se pinta una sola vez por tamaño).
class _DotGridPainter extends CustomPainter {
  static const double _step = 26.0;
  static const double _radius = 1.0;
  static const Color _color = Color(0x1400FF9D); // puntos esmeralda ~8%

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
