import 'package:flutter/material.dart';

/// Tema líquido / vidrio (glassmorphism) oscuro.
/// Acentos verde y cian fluorescentes. Sin diseños planos ni genéricos.
class AppTheme {
  AppTheme._();

  // Colores de acento fluorescente
  static const Color accentGreen = Color(0xFF00FF9D); // verde fluorescente
  static const Color accentCyan = Color(0xFF00F2FF);  // cian fluorescente
  static const Color accentDanger = Color(0xFFFF3B30); // rojo para alertas (stock negativo)

  // Bordes translúcidos de acento (Paso 14: contraste del vendedor).
  // Misma paleta que los acentos, ~50% de opacidad para vidrio.
  static const Color borderEmerald = Color(0x8000FF9D);
  static const Color borderCyan = Color(0x8000F2FF);
  static const Color borderDanger = Color(0x80FF3B30);

  // Colores de superficie vidriosa
  static const Color glassSurface = Color(0x1AFFFFFF);      // blanco translúcido oscuro
  static const Color glassSurfaceStrong = Color(0x33FFFFFF);  // más opaco
  static const Color glassBorder = Color(0x4DFFFFFF);         // borde de vidrio

  // Fondo oscuro profundo
  static const Color surfaceDark = Color(0xFF121216);

  /// Estilo editorial de importes (Paso 13-14): peso fuerte, tracking
  /// cerrado y **cifras tabulares** (`FontFeature.tabularFigures()`,
  /// constructor const confirmado en la API oficial de dart:ui) para
  /// que los importes queden alineados en columnas — lectura rápida
  /// en caja. Combinar con el color de cada fila vía
  /// `.merge(AppTheme.money)`.
  static const TextStyle money = TextStyle(
    fontWeight: FontWeight.w800,
    letterSpacing: -0.2,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static final ThemeData dark = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: surfaceDark,
    cardColor: surfaceDark,
    dividerColor: glassBorder,

    colorScheme: const ColorScheme.dark(
      surface: surfaceDark,
      primary: accentGreen,
      secondary: accentCyan,
      error: accentDanger,
      onPrimary: Color(0xFF000000),
      onSecondary: Color(0xFF000000),
      onSurface: Color(0xFFFFFFFF),
    ),

    textTheme: const TextTheme(
      displayLarge: TextStyle(
        color: Color(0xFFFFFFFF),
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      bodyLarge: TextStyle(
        color: Color(0xFFE8E8EA),
        fontSize: 16,
      ),
      bodyMedium: TextStyle(
        color: Color(0xFFB8B8C0),
        fontSize: 14,
      ),
      labelLarge: TextStyle(
        color: Color(0xFF00FF9D),
        fontWeight: FontWeight.w700,
        fontSize: 14,
      ),
    ),

    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accentGreen,
        foregroundColor: Colors.black,
        elevation: 0,
        shadowColor: accentGreen.withValues(alpha: 0.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: glassSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: glassBorder, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: glassBorder, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: accentCyan, width: 2),
      ),
    ),
  );

  static final ThemeData light = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFF5F7FA),
    colorScheme: const ColorScheme.light(
      surface: const Color(0xFFFFFFFF),
      primary: accentGreen,
      secondary: accentCyan,
      error: accentDanger,
    ),
  );
}

/// Widget de tarjeta de vidrio reutilizable (esqueleto).
///
/// [borderColor]/[borderWidth] permiten bordes translúcidos de acento
/// (Paso 14) sin tocar los usages existentes (defaults intactos).
class GlassCard extends StatelessWidget {
  final Widget child;
  final double? blur;
  final Color? color;
  final BorderRadius? borderRadius;
  final Color? borderColor;
  final double borderWidth;

  const GlassCard({
    super.key,
    required this.child,
    this.blur,
    this.color,
    this.borderRadius,
    this.borderColor,
    this.borderWidth = 1.5,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(20),
      child: Container(
        decoration: BoxDecoration(
          color: color ?? AppTheme.glassSurface,
          border: Border.all(
            color: borderColor ?? AppTheme.glassBorder,
            width: borderWidth,
          ),
          borderRadius: borderRadius ?? BorderRadius.circular(20),
        ),
        child: child,
      ),
    );
  }
}

/// Botón de vidrio fluorescente.
class GlassButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final Color? color;

  const GlassButton({
    super.key,
    required this.child,
    this.onPressed,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          decoration: BoxDecoration(
            color: color ?? AppTheme.accentGreen,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: (color ?? AppTheme.accentGreen).withValues(alpha: 0.4),
                blurRadius: 12,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}
