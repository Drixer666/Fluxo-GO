import 'package:flutter/material.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';

/// Fondo de las pantallas (Paso 16 — Material You Expressivo).
///
/// Superficies **tonales planas** estilo Mock 10: degradado vertical
/// entre tonos de superficie + un resplandor radial estático muy
/// suave arriba a la izquierda. Sin animación continua, sin blur y
/// sin repaint por frame: es la opción más liviana para el Moto G53
/// y respeta de forma natural `disableAnimations` (nada que animar).
///
/// El movimiento de la app vive en las transiciones de ruta y el
/// stagger (Paso 13/14), que conservan sus propios controles
/// (sistema + interruptor in-app + TickerMode por rama).
class AppBackground extends StatelessWidget {
  const AppBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return const RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF10231A),
              AppTheme.surfaceDim,
              Color(0xFF0A1410),
            ],
            stops: [0.0, 0.45, 1.0],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -140,
              left: -90,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Color(0x2600FF9D),
                      Color(0x0000FF9D),
                    ],
                  ),
                ),
                child: SizedBox(width: 340, height: 340),
              ),
            ),
            Positioned(
              bottom: -160,
              right: -100,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Color(0x1C00F2FF),
                      Color(0x0000F2FF),
                    ],
                  ),
                ),
                child: SizedBox(width: 360, height: 360),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
