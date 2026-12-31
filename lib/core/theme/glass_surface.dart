import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'app_theme.dart';

/// Superficie Liquid Glass del rediseño (Paso 15).
///
/// - Relleno translúcido (por defecto alfa ~0.09, rango 0.06–0.13).
/// - Borde especular hairline de 1 px con énfasis superior/izquierdo
///   (gradiente lineal blanco→borde→transparente).
/// - Refracción perimetral simulada: segundo trazo interior con
///   gradiente esmeralda→transparente→cian a baja alfa.
/// - El desenfoque real ([blurred]) es **opcional y puntual**: solo
///   para el dock inferior y el panel de cobro. Nunca en listas ni
///   ítems repetitivos (verificado por grep en el informe); el resto
///   de superficies usa solo el painter (fallback nativo permanente,
///   sin shaders: cero costo de compilación en gama media).
///
/// El borde por defecto es [AppTheme.glassBorder]; en bloques clave
/// se pasa un color de acento translúcido.
class GlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color fillColor;
  final Color borderColor;
  final double borderWidth;
  final BorderRadius borderRadius;

  /// Desenfoque real del fondo (solo superficies puntuales).
  final bool blurred;

  const GlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.fillColor = const Color(0x17FFFFFF), // blanco ~9%
    this.borderColor = AppTheme.glassBorder,
    this.borderWidth = 1.0,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.blurred = false,
  });

  @override
  Widget build(BuildContext context) {
    final content = padding == null ? child : Padding(padding: padding!, child: child);

    return ClipRRect(
      borderRadius: borderRadius,
      child: Stack(
        children: [
          if (blurred)
            Positioned.fill(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: ColoredBox(color: fillColor),
              ),
            ),
          Positioned.fill(
            child: CustomPaint(
              painter: _GlassPainter(
                fillColor: blurred ? Colors.transparent : fillColor,
                borderColor: borderColor,
                borderWidth: borderWidth,
                radius: borderRadius.topLeft.x,
              ),
            ),
          ),
          content,
        ],
      ),
    );
  }
}

/// Painter del vidrio: relleno + especular hairline + refracción
/// perimetral interior. Estático (shouldRepaint solo si cambia la
/// config): costo de un solo paint por superficie.
class _GlassPainter extends CustomPainter {
  final Color fillColor;
  final Color borderColor;
  final double borderWidth;
  final double radius;

  const _GlassPainter({
    required this.fillColor,
    required this.borderColor,
    required this.borderWidth,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // Relleno translúcido.
    canvas.drawRRect(rrect, Paint()..color = fillColor);

    // Borde especular hairline (1 px): gradiente con énfasis
    // superior/izquierdo (blanco arriba → borde en el resto).
    final spec = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(Colors.white, borderColor, 0.25)!,
          borderColor,
          borderColor.withValues(alpha: 0.55),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, spec);

    // Refracción perimetral simulada: trazo interior suave hacia
    // adentro (esmeralda → transparente → cian, alfa baja).
    final innerRect = rect.deflate(2.5);
    if (!innerRect.isEmpty) {
      final inner = RRect.fromRectAndRadius(
        innerRect,
        Radius.circular((radius - 2.5).clamp(0.0, radius)),
      );
      final refr = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.borderEmerald.withValues(alpha: 0.35),
            Colors.transparent,
            AppTheme.borderCyan.withValues(alpha: 0.3),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(innerRect);
      canvas.drawRRect(inner, refr);
    }
  }

  @override
  bool shouldRepaint(_GlassPainter old) =>
      old.fillColor != fillColor ||
      old.borderColor != borderColor ||
      old.borderWidth != borderWidth ||
      old.radius != radius;
}
