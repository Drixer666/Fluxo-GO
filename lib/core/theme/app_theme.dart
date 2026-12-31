import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferencia persistida de tema Día (Papel & Tinta) / Noche (Grafito & Cobre).
class FluxoThemeMode {
  FluxoThemeMode._();

  static const String _key = 'fluxo_theme_mode';
  static final ValueNotifier<ThemeMode> notifier =
      ValueNotifier<ThemeMode>(ThemeMode.dark);

  static bool get isDark => notifier.value == ThemeMode.dark;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == 'light') {
        notifier.value = ThemeMode.light;
      } else {
        notifier.value = ThemeMode.dark;
      }
    } catch (e) {
      debugPrint('FluxoThemeMode.load falló: $e');
    }
  }

  static Future<void> setDark(bool dark) async {
    notifier.value = dark ? ThemeMode.dark : ThemeMode.light;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, dark ? 'dark' : 'light');
    } catch (e) {
      debugPrint('FluxoThemeMode.setDark no pudo persistir: $e');
    }
  }
}

/// Sistema de diseño **Mostrador Editorial** para Fluxo GO.
///
/// Identidad dual de alto contraste sin *glassmorphism* ni `BackdropFilter`
/// pesado (alto rendimiento en gama media):
/// - **Noche (Grafito & Cobre):** fondo `#151210`, tarjeta `#201B18`,
///   tinta `#F7F1E6`, cobre `#F0784B`, acción Cobrar `#46B985`.
/// - **Día (Papel & Tinta):** fondo `#F6F1E7`, tarjeta `#FFFDF8`,
///   tinta `#1B1714`, cobre `#C84B24`, acción Cobrar `#1E5E43`.
///
/// Conserva los nombres públicos históricos (`accentGreen`, `accentCyan`,
/// `surfaceContainer`, `GlassCard`, `GlassButton`, etc.) para no romper
/// ningún módulo ni test existente.
class AppTheme {
  AppTheme._();

  // === Paleta semántica (Modo Noche — Grafito & Cobre) ===
  static const Color accentGreen = Color(0xFF46B985); // Cobrar / Éxito
  static const Color accentCyan = Color(0xFFF0784B); // Cobre Mostrador (acentos/títulos)
  static const Color accentDanger = Color(0xFFF97066); // Alerta / Stock negativo / Anular
  static const Color accentWarning = Color(0xFFF2B441); // Stock bajo / Fiado

  static const Color surfaceDim = Color(0xFF151210); // Grafito cálido
  static const Color surfaceContainer = Color(0xFF201B18); // Tarjeta elevada
  static const Color surfaceContainerHigh = Color(0xFF2A2420); // Buscador / filas
  static const Color onPrimaryDark = Color(0xFF0E2118); // Texto sobre Cobrar
  static const Color darkText = Color(0xFFF7F1E6); // Papel hueso (>14:1)
  static const Color darkTextSecondary = Color(0xFFB8AEA2); // Meta (>7:1)

  // === Paleta semántica (Modo Día — Papel & Tinta) ===
  static const Color dayCanvas = Color(0xFFF6F1E7);
  static const Color daySurface = Color(0xFFFFFDF8);
  static const Color daySunken = Color(0xFFECE5D8);
  static const Color dayBorder = Color(0xFFD8CEBE);
  static const Color dayInk = Color(0xFF1B1714);
  static const Color dayInkSecondary = Color(0xFF5C534A);
  static const Color dayCopper = Color(0xFFC84B24);
  static const Color dayOlive = Color(0xFF1E5E43);
  static const Color dayDanger = Color(0xFFB42318);
  static const Color dayWarning = Color(0xFFB86B0A);

  // Bordes táctiles sólidos (sin brillo neón).
  static const Color borderEmerald = Color(0x9946B985);
  static const Color borderCyan = Color(0x99F0784B);
  static const Color borderDanger = Color(0x99F97066);

  static const Color glassSurface = Color(0xFF2A2420);
  static const Color glassSurfaceStrong = Color(0xFF362F2A);
  static const Color glassBorder = Color(0xFF3B332E);
  static const Color surfaceDark = Color(0xFF201B18);

  /// Estilo tabular editorial para importes, subtotales y códigos.
  static const TextStyle money = TextStyle(
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static final ThemeData dark = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: surfaceDim,
    colorScheme: const ColorScheme.dark(
      surface: surfaceContainer,
      primary: accentGreen,
      secondary: accentCyan,
      tertiary: accentWarning,
      error: accentDanger,
      onPrimary: onPrimaryDark,
      onSecondary: Color(0xFF1E0D07),
      onSurface: darkText,
      secondaryContainer: accentCyan,
      onSecondaryContainer: Color(0xFFFFFDF8),
      surfaceContainerLow: Color(0xFF191512),
      surfaceContainer: surfaceContainer,
      surfaceContainerHigh: surfaceContainerHigh,
      outlineVariant: glassBorder,
      onSurfaceVariant: darkTextSecondary,
    ),
    textTheme: const TextTheme(
      displayLarge: TextStyle(
        color: darkText,
        fontWeight: FontWeight.w800,
        letterSpacing: -1.0,
      ),
      headlineSmall: TextStyle(
        color: darkText,
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        height: 1.12,
      ),
      titleMedium: TextStyle(
        color: darkText,
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
      labelLarge: TextStyle(
        color: accentCyan,
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.0,
      ),
      bodyLarge: TextStyle(color: darkText, fontSize: 15),
      bodyMedium: TextStyle(color: darkTextSecondary, fontSize: 13),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: surfaceDim,
      foregroundColor: darkText,
      elevation: 0,
      centerTitle: false,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: glassBorder, width: 1.2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: darkText,
      contentTextStyle: const TextStyle(
        color: surfaceDim,
        fontWeight: FontWeight.w700,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accentGreen,
        foregroundColor: onPrimaryDark,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surfaceContainerHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: glassBorder, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: glassBorder, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: accentCyan, width: 2),
      ),
    ),
  );

  static final ThemeData light = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: dayCanvas,
    colorScheme: const ColorScheme.light(
      surface: daySurface,
      primary: dayOlive,
      secondary: dayCopper,
      tertiary: dayWarning,
      error: dayDanger,
      onPrimary: daySurface,
      onSecondary: daySurface,
      onSurface: dayInk,
      secondaryContainer: dayCopper,
      onSecondaryContainer: daySurface,
      surfaceContainerLow: dayCanvas,
      surfaceContainer: daySurface,
      surfaceContainerHigh: daySunken,
      outlineVariant: dayBorder,
      onSurfaceVariant: dayInkSecondary,
    ),
    textTheme: const TextTheme(
      displayLarge: TextStyle(
        color: dayInk,
        fontWeight: FontWeight.w800,
        letterSpacing: -1.0,
      ),
      headlineSmall: TextStyle(
        color: dayInk,
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        height: 1.12,
      ),
      titleMedium: TextStyle(
        color: dayInk,
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
      labelLarge: TextStyle(
        color: dayCopper,
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.0,
      ),
      bodyLarge: TextStyle(color: dayInk, fontSize: 15),
      bodyMedium: TextStyle(color: dayInkSecondary, fontSize: 13),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: dayCanvas,
      foregroundColor: dayInk,
      elevation: 0,
      centerTitle: false,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: daySurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: dayInk, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dayInk,
      contentTextStyle: const TextStyle(
        color: daySurface,
        fontWeight: FontWeight.w700,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: daySurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: dayBorder, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: dayBorder, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: dayCopper, width: 2),
      ),
    ),
  );
}

/// Tarjeta editorial táctil (mantiene el nombre `GlassCard` para compatibilidad
/// total con todos los módulos existentes). Sin blur costoso.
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
    this.borderWidth = 1.2,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = borderRadius ?? BorderRadius.circular(18);
    final bg = color ?? (isDark ? AppTheme.surfaceContainer : AppTheme.daySurface);
    final stroke = borderColor ??
        (isDark ? AppTheme.glassBorder : AppTheme.dayBorder);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: stroke, width: borderWidth),
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: isDark
                ? const Color(0x55000000)
                : const Color(0x221B1714),
            offset: const Offset(0, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: child,
      ),
    );
  }
}

/// Botón táctil editorial (mantiene el nombre `GlassButton` por compatibilidad).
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
    final radius = BorderRadius.circular(14);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: radius,
        child: Ink(
          decoration: BoxDecoration(
            color: color ?? AppTheme.accentGreen,
            borderRadius: radius,
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                offset: Offset(0, 2),
                blurRadius: 0,
              ),
            ],
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}
