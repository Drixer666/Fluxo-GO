import 'package:material_ui/material_ui.dart';
import 'motion_prefs.dart';

/// Entrada escalonada (stagger) sutil: fade + deslizamiento corto por
/// hijo, siguiendo el patrón oficial de staggered animations
/// (docs.flutter.dev/ui/animations/staggered-animations): un único
/// [AnimationController] y un [Interval] por hijo.
///
/// - Sutil y finito: solo `forward`, sin repeat (el Ticker muere solo).
/// - Topado por [maxAnimated]: las listas largas no generan esperas
///   de segundos (los hijos excedentes aparecen estáticos).
/// - Se reinicia cuando cambia [reloadToken] (recargas/filtros).
/// - Reduced motion (sistema o [MotionPrefs]): estático, sin Ticker.
class StaggeredEntrance extends StatefulWidget {
  final List<Widget> children;

  /// Cambiar este valor reinicia la secuencia (p. ej. la fecha
  /// seleccionada o un contador de recargas).
  final Object? reloadToken;

  /// Cuántos hijos animados como máximo (resto estático).
  final int maxAnimated;

  final Duration itemDuration;
  final Duration stagger;

  const StaggeredEntrance({
    super.key,
    required this.children,
    this.reloadToken,
    this.maxAnimated = 12,
    this.itemDuration = const Duration(milliseconds: 240),
    this.stagger = const Duration(milliseconds: 45),
  });

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _played = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _totalDuration(),
    );
    MotionPrefs.notifier.addListener(_onMotionPrefChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(StaggeredEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadToken != widget.reloadToken ||
        oldWidget.children.length != widget.children.length) {
      _controller.duration = _totalDuration();
      if (!_reduceMotion()) {
        _controller.forward(from: 0);
      } else {
        _controller.value = 1;
      }
      _played = true;
    }
  }

  @override
  void dispose() {
    MotionPrefs.notifier.removeListener(_onMotionPrefChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onMotionPrefChanged() {
    if (mounted) _syncMotion();
  }

  bool _reduceMotion() {
    final mq = MediaQuery.maybeOf(context);
    return (mq?.disableAnimations ?? false) || MotionPrefs.reduceMotion;
  }

  /// Aplica la preferencia de movimiento: con reduce, frame estático
  /// visible (value = 1) y sin Ticker; sin reduce, reproduce una vez.
  void _syncMotion() {
    if (_reduceMotion()) {
      if (_controller.isAnimating) _controller.stop();
      _controller.value = 1;
      return;
    }
    if (!_played) {
      _played = true;
      _controller.forward(from: 0);
    }
  }

  int get _animatedCount =>
      widget.children.length.clamp(0, widget.maxAnimated);

  Duration _totalDuration() {
    final n = _animatedCount;
    if (n <= 0) return const Duration(milliseconds: 1);
    return widget.itemDuration + widget.stagger * (n - 1);
  }

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: widget.children,
    );
    if (_reduceMotion() || _animatedCount == 0) return column;

    final total = _controller.duration!.inMilliseconds.toDouble();
    if (total <= 0) return column;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < widget.children.length; i++) _item(i, total),
      ],
    );
  }

  Widget _item(int i, double total) {
    final child = widget.children[i];
    if (i >= _animatedCount) return child;

    final startMs = widget.stagger.inMilliseconds * i;
    final endMs = startMs + widget.itemDuration.inMilliseconds;
    final interval = Interval(
      (startMs / total).clamp(0.0, 1.0),
      (endMs / total).clamp(0.0, 1.0),
      curve: Curves.easeOut,
    );

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = interval.transform(_controller.value);
        // SOLO opacidad (Paso 21): sin Transform.translate. Con
        // transforms en listas el área de toque migra respecto a lo
        // pintado (issue oficial flutter/flutter #39656). Opacity no
        // altera geometría ni hit-test.
        return Opacity(opacity: t, child: child);
      },
      child: child,
    );
  }
}
