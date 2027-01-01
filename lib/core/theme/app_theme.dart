import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferencia persistida de tema Día (Papel & Tinta) / Noche (Grafito & Cobre).
class FluxoThemeMode {
  FluxoThemeMode._();

  static const String _key = 'fluxo_theme_mode';
  static final ValueNotifier<ThemeMode> notifier = ValueNotifier<ThemeMode>(
    ThemeMode.dark,
  );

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

/// Sistema de diseño **FluxoGO — Rediseño 2027** (especificación textual
/// `fluxogo_rediseño_ui_prompt.md`).
///
/// Paleta única de alto contraste sobre grafito cálido, sin
/// *glassmorphism* ni `BackdropFilter` pesado (alto rendimiento en gama
/// media): base `#12110F`, tarjetas `#1C1A17`, inputs `#181613`,
/// acción primaria menta `#3ED598`, acento/activo coral `#F28B5B`.
///
/// Los nombres públicos históricos (`accentGreen`, `accentCyan`,
/// `surfaceContainer`, `GlassCard`, `GlassButton`, etc.) se conservan
/// REMAPEADOS a la paleta nueva: ningún módulo existente se rompe y
/// todos adoptan el rediseño. El modo Día (Papel & Tinta) conserva su
/// propia paleta (el rediseño especifica solo la identidad oscura).
class AppTheme {
  AppTheme._();

  // === Paleta canónica del rediseño 2027 (modo Noche) ===
  static const Color bgBase = Color(0xFF12110F); // Fondo principal
  static const Color bgDot = Color(0xFF23201B); // Puntos del dot_matrix
  static const Color surfaceCard = Color(0xFF1C1A17); // Tarjetas/burbujas
  static const Color surfaceInput = Color(0xFF181613); // Inputs/busca/chips
  static const Color surfaceNav = Color(0xFF141210); // Nav inferior
  static const Color borderSubtle = Color(0xFF2E2A24); // Bordes 1.0 px
  static const Color mint = Color(0xFF3ED598); // Acción primaria
  static const Color mintBgSoft = Color(0xFF162922); // Pills/íconos menta
  static const Color coral = Color(0xFFF28B5B); // Activo/acentos/alertas
  static const Color coralBgSoft = Color(0xFF2B201A); // Fondos coral suaves
  static const Color coralBorderSoft = Color(0xFF6E4431); // Borde coral ~40%
  static const Color dangerBgSoft = Color(0xFF351E1B); // Badge urgente
  static const Color dangerText = Color(0xFFF87171); // Vencimiento urgente
  static const Color textPrimary = Color(0xFFF5F3EE); // Títulos/montos
  static const Color textSecondary = Color(0xFF9C968C); // Subtítulos/meta
  static const Color textMuted = Color(0xFF746F66); // Iconos inactivos
  static const Color textOnAccent = Color(0xFF11100E); // Texto sobre acento

  // === Aliases históricos (remapeados: compatibilidad total) ===
  static const Color accentGreen = mint; // Cobrar / Éxito → menta
  static const Color accentCyan = coral; // Acentos/títulos → coral
  static const Color accentDanger = dangerText; // Alerta / Anular
  static const Color accentWarning = Color(0xFFF2B45B); // Stock bajo / Fiado
  static const Color surfaceDim = bgBase; // Fondo de pantalla
  static const Color surfaceContainer = surfaceCard; // Tarjeta elevada
  static const Color surfaceContainerHigh = surfaceInput; // Buscador / filas
  static const Color onPrimaryDark = textOnAccent; // Texto sobre acento
  static const Color darkText = textPrimary; // Tinta principal
  static const Color darkTextSecondary = textSecondary; // Meta

  // === Paleta semántica (Modo Día — Papel & Tinta; sin cambios) ===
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

  // Bordes táctiles (ment 55% / coral 40% ≈ #6E4431 / danger).
  static const Color borderEmerald = Color(0x8C3ED598);
  static const Color borderCyan = Color(0x66F28B5B);
  static const Color borderDanger = Color(0x99F87171);

  static const Color glassSurface = coralBgSoft;
  static const Color glassSurfaceStrong = coralBgSoft;
  static const Color glassBorder = borderSubtle;
  static const Color surfaceDark = surfaceCard;

  /// Estilo tabular editorial para importes, subtotales y códigos.
  static const TextStyle money = TextStyle(
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  // === Tipografía del rediseño (especificación §1) ===

  /// Título de pantalla en header: 26-28 px, w700, ls -0.4.
  static const TextStyle tituloPantalla = TextStyle(
    fontSize: 27,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
    color: textPrimary,
  );

  /// Subtítulo bajo el título: 13 px, textSecondary.
  static const TextStyle subtituloPantalla = TextStyle(
    fontSize: 13,
    color: textSecondary,
  );

  /// Etiquetas de sección en mayúsculas: 11 px, w600, ls 0.8.
  static const TextStyle labelSeccion = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.8,
    color: textSecondary,
  );

  /// Título de tarjeta / ítem: 15-16 px, w600.
  static const TextStyle tituloTarjeta = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: textPrimary,
  );

  /// Monto hero (S/ 485.00): 30-32 px, w700, cifras tabulares. El color
  /// lo pone cada pantalla (menta para cobrar/esperado, coral para deber).
  static const TextStyle montoHero = TextStyle(
    fontSize: 31,
    fontWeight: FontWeight.w700,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static final ThemeData dark = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: bgBase,
    colorScheme: const ColorScheme.dark(
      surface: surfaceCard,
      primary: mint,
      secondary: coral,
      tertiary: accentWarning,
      error: dangerText,
      onPrimary: textOnAccent,
      onSecondary: textOnAccent,
      onSurface: textPrimary,
      secondaryContainer: coral,
      onSecondaryContainer: textOnAccent,
      surfaceContainerLow: Color(0xFF161311),
      surfaceContainer: surfaceCard,
      surfaceContainerHigh: surfaceInput,
      outlineVariant: borderSubtle,
      onSurfaceVariant: textSecondary,
    ),
    textTheme: const TextTheme(
      displayLarge: TextStyle(
        color: textPrimary,
        fontWeight: FontWeight.w800,
        letterSpacing: -1.0,
      ),
      headlineSmall: TextStyle(
        color: textPrimary,
        fontSize: 27,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.12,
      ),
      titleMedium: TextStyle(
        color: textPrimary,
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
      labelLarge: TextStyle(
        color: coral,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
      ),
      bodyLarge: TextStyle(color: textPrimary, fontSize: 15),
      bodyMedium: TextStyle(color: textSecondary, fontSize: 13),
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
    this.borderWidth = 1.0, // rediseño 2027: borde sutil de 1.0 px
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = borderRadius ?? BorderRadius.circular(18);
    final bg =
        color ?? (isDark ? AppTheme.surfaceContainer : AppTheme.daySurface);
    final stroke =
        borderColor ?? (isDark ? AppTheme.glassBorder : AppTheme.dayBorder);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: stroke, width: borderWidth),
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: isDark ? const Color(0x55000000) : const Color(0x221B1714),
            offset: const Offset(0, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: ClipRRect(borderRadius: radius, child: child),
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
