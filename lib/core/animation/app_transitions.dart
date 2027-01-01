import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'motion_prefs.dart';

/// Transición fluida de ruta para las rutas full-screen de Fluxo GO.
///
/// Wrapper fino sobre la API oficial de go_router
/// ([CustomTransitionPage] / [NoTransitionPage]): fade + deslizamiento
/// sutil hacia arriba (220 ms entrada, 200 ms salida, easeOutCubic /
/// easeInCubic).
///
/// Si el movimiento está reducido —preferencia del sistema
/// (`MediaQuery.disableAnimations`) o interruptor in-app
/// ([MotionPrefs])— se usa [NoTransitionPage] (cambio instantáneo,
/// sin animación).
Page<dynamic> customSlidePage({
  required BuildContext context,
  required GoRouterState state,
  required Widget child,
}) {
  final mq = MediaQuery.maybeOf(context);
  final systemReduce = mq?.disableAnimations ?? false;
  final reduce = systemReduce || MotionPrefs.reduceMotion;

  if (reduce) {
    return NoTransitionPage(key: state.pageKey, child: child);
  }

  return CustomTransitionPage(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.035),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}
