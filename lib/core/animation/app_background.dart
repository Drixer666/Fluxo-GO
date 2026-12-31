import 'package:flutter/material.dart';
import 'motion_prefs.dart';

/// Canvas base del rediseño Liquid Glass (Paso 15).
///
/// Capas (pensadas para Android de gama media — Moto G53 5G,
/// `720x1600`):
/// 1. Base obsidiana `#040807` (sólida, un solo paint).
/// 2. *Mesh gradient* compuesto: cuatro focos radiales (esmeralda,
///    teal, cian y pizarra) desplazados cerca de bordes/esquinas,
///    animados en **compositor** (`AnimatedBuilder` sobre [Align]:
///    solo cambia la posición del subtree, sin repaint del gradiente
///    ni fragment shaders). Deriva lenta de 18 s ida y vuelta.
/// 3. Grano sutil estático ([_GrainPainter], mezcla suave ~0.03):
///    se pinta una sola vez y reduce el *banding* del mesh sin tocar
///    la legibilidad.
///
/// Todo va dentro de un [RepaintBoundary]: el repaint queda aislado
/// del contenido de la página.
///
/// **Fallback garantizado**: sin shaders que compilar — si el
/// compositor no anima, el fondo sigue siendo el mesh estático.
///
/// **Reducir movimiento**: si el sistema desactiva animaciones
/// (`MediaQuery.disableAnimations`) o el interruptor in-app
/// ([MotionPrefs]) está activo, se renderiza un frame estático (el
/// Ticker se detiene; costo cero). [TickerMode] pausa el Ticker
/// cuando la ruta queda cubierta por otra opaca **o cuando su pestaña
/// no está activa** (ver `BranchTickerHost`, Paso 14).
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

  /// Un foco del mesh: deriva entre dos alineaciones de borde.
  Widget _foco(
    Alignment desde,
    Alignment hasta,
    Color color,
    double size,
  ) {
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Align(
          alignment: Alignment.lerp(desde, hasta, _controller.value)!,
          child: child,
        ),
        child: _GlowBlob(color: color, size: size),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Base obsidiana.
            const ColoredBox(color: Color(0xFF040807)),

            // 2. Mesh gradient por focos en bordes/esquinas.
            _foco(
              const Alignment(-0.95, -0.95), // esmeralda sup-izq
              const Alignment(-0.55, -0.6),
              const Color(0x3D00FF9D),
              380,
            ),
            _foco(
              const Alignment(0.95, -0.8), // teal sup-der
              const Alignment(0.6, -0.45),
              const Color(0x2E00C9A7),
              340,
            ),
            _foco(
              const Alignment(0.9, 0.95), // cian inf-der
              const Alignment(0.5, 0.55),
              const Color(0x3300F2FF),
              360,
            ),
            _foco(
              const Alignment(-0.9, 0.9), // pizarra inf-izq
              const Alignment(-0.5, 0.5),
              const Color(0x402E4A5E),
              300,
            ),

            // 3. Grano sutil (una sola vez; estático).
            const Positioned.fill(
              child: CustomPaint(painter: _GrainPainter()),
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

/// Grano fino determinista en mezcla suave: hash entero por punto
/// (sin asignaciones por frame; se pinta una sola vez y el raster
/// queda cacheado en el [RepaintBoundary] padre).
class _GrainPainter extends CustomPainter {
  static const double _step = 4.0;
  static const double _radius = 0.8;

  const _GrainPainter();

  static double _hash(int x, int y) {
    var h = (x * 374761393 + y * 668265263) & 0xFFFFFFFF;
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final blanco = Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.4);
    final negro = Paint()..color = const Color(0xFF000000).withValues(alpha: 0.4);
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..blendMode = BlendMode.softLight,
    );
    var yi = 0;
    for (double y = _step / 2; y < size.height; y += _step, yi++) {
      var xi = 0;
      for (double x = _step / 2; x < size.width; x += _step, xi++) {
        final paint = _hash(xi, yi) < 0.5 ? blanco : negro;
        canvas.drawCircle(Offset(x, y), _radius, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
