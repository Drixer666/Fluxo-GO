import 'package:flutter/material.dart';

/// Tema líquido / vidrio (glassmorphism) oscuro.
/// Acentos verde y cian fluorescentes. Sin diseños planos ni genéricos.
class AppTheme {
  AppTheme._();

  // Colores de acento fluorescente
  static const Color accentGreen = Color(0xFF00FF9D); // verde fluorescente
  static const Color accentCyan = Color(0xFF00F2FF);  // cian fluorescente
  static const Color accentDanger = Color(0xFFFF3B30); // rojo para alertas (stock negativo)

  // === Superficies tonales M3 (Paso 16, Material You Expressivo) ===
  // Jerarquía por tonos de superficie, sin blur ni sombras.
  static const Color surfaceDim = Color(0xFF0B1712); // fondo de pantalla
  static const Color surfaceContainer = Color(0xFF12241B); // tarjetas
  static const Color surfaceContainerHigh = Color(0xFF1B3327); // buscador, filas
  static const Color onPrimaryDark = Color(0xFF00301F); // texto sobre esmeralda
  static const Color darkText = Color(0xFFE8F5EE); // texto principal
  static const Color darkTextSecondary = Color(0xFF9DB8AA); // texto secundario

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
      onSurface: Color(0xFFE8F5EE),
      // Tonales M3 (Paso 17): el kit expresivo lee secondaryContainer
      // (thumb destacado = esmeralda), outlineVariant y surfaceContainer*.
      secondaryContainer: accentGreen,
      onSecondaryContainer: Color(0xFF00301F),
      surfaceContainerLow: Color(0xFF0E1D15),
      surfaceContainer: Color(0xFF12241B),
      surfaceContainerHigh: Color(0xFF1B3327),
      outlineVariant: Color(0x33FFFFFF),
      onSurfaceVariant: Color(0xFF9DB8AA),
    ),

    textTheme: const TextTheme(
      displayLarge: TextStyle(
        color: Color(0xFFFFFFFF),
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      // Escala expresiva (Paso 16): saludo editorial y títulos de sección.
      headlineSmall: TextStyle(
        color: Color(0xFFE8F5EE),
        fontSize: 27,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
        height: 1.15,
      ),
      titleMedium: TextStyle(
        color: Color(0xFFE8F5EE),
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
      labelLarge: TextStyle(
        color: Color(0xFF00F2FF),
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
      bodyLarge: TextStyle(
        color: Color(0xFFE8E8EA),
        fontSize: 16,
      ),
      bodyMedium: TextStyle(
        color: Color(0xFFB8B8C0),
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
      borderRadius: borderRadius ?? BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          // Paso 16: superficie tonal M3 por defecto (sin blur).
          color: color ?? AppTheme.surfaceContainer,
          border: Border.all(
            color: borderColor ?? const Color(0x1FFFFFFF),
            width: borderWidth,
          ),
          borderRadius: borderRadius ?? BorderRadius.circular(24),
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
        // Paso 17: píldora M3 plena, sin sombra de desenfoque (costo).
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          decoration: BoxDecoration(
            color: color ?? AppTheme.accentGreen,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}
