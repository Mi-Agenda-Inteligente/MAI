import 'package:flutter/material.dart';

// region Modelos y paletas

/// Temas de color para personalización ("Tema"). Existen temas normales (colores
/// suaves) y temas específicos para contraste alto (alta legibilidad y bordes
/// bien marcados).
class AppThemeOption {
  /// Identificador guardado en la API (columna `tema`). No modificar ids ya en
  /// uso para no perder selecciones guardadas.
  final String id;

  /// Nombre visible del tema en pantalla.
  final String label;

  /// Color base/muestra del tema (se usa en selectores y vistas previas).
  final Color seed;

  /// Esquema explícito opcional. Si es null, se construye desde `seed`.
  final ColorScheme? scheme;

  /// Indica si este tema pertenece al conjunto exclusivo de contraste alto.
  final bool highContrastOnly;

  /// Crea una opción de tema con su id, etiqueta y color base.
  const AppThemeOption(
    this.id,
    this.label,
    this.seed, {
    this.scheme,
    this.highContrastOnly = false,
  });
}

ColorScheme _pikminScheme({
  required Color primary,
  required Color onPrimary,
  required Color primaryContainer,
  required Color onPrimaryContainer,
  required Color secondaryContainer,
  required Color onSecondaryContainer,
  required Color surface,
  required Color onSurface,
  required Color outlineVariant,
}) {
  final seedScheme = ColorScheme.fromSeed(seedColor: primary);
  return seedScheme.copyWith(
    brightness: Brightness.light,
    primary: primary,
    onPrimary: onPrimary,
    primaryContainer: primaryContainer,
    onPrimaryContainer: onPrimaryContainer,
    secondaryContainer: secondaryContainer,
    onSecondaryContainer: onSecondaryContainer,
    surface: surface,
    onSurface: onSurface,
    onSurfaceVariant: onSurface.withAlpha(210),
    outline: onSurface,
    outlineVariant: outlineVariant,
  );
}

ColorScheme _highContrastScheme({
  required Color primary,
  required Color onPrimary,
  required Color secondaryContainer,
}) {
  const pureWhite = Color(0xFFFFFFFF);
  const pureBlack = Color(0xFF000000);
  const nearBlack = Color(0xFF111111);

  return ColorScheme(
    brightness: Brightness.light,
    primary: primary,
    onPrimary: onPrimary,
    primaryContainer: pureWhite,
    onPrimaryContainer: pureBlack,
    secondary: primary,
    onSecondary: onPrimary,
    secondaryContainer: secondaryContainer,
    onSecondaryContainer: pureBlack,
    tertiary: primary,
    onTertiary: onPrimary,
    tertiaryContainer: pureWhite,
    onTertiaryContainer: pureBlack,
    error: const Color(0xFF9B0000),
    onError: pureWhite,
    errorContainer: const Color(0xFFFFE5E5),
    onErrorContainer: pureBlack,
    surface: pureWhite,
    onSurface: pureBlack,
    onSurfaceVariant: nearBlack,
    surfaceContainerLowest: pureWhite,
    surfaceContainerLow: pureWhite,
    surfaceContainer: secondaryContainer,
    surfaceContainerHigh: secondaryContainer,
    surfaceContainerHighest: pureWhite,
    outline: pureBlack,
    outlineVariant: pureBlack,
    shadow: pureBlack,
    scrim: pureBlack,
    inverseSurface: pureBlack,
    onInverseSurface: pureWhite,
    inversePrimary: const Color(0xFF90C2FF),
  );
}

/// Temas normales (cuando contraste_alto es false).
const appThemes = [
  AppThemeOption('azul', 'Azul', Color(0xFF1B5DA8)),
  AppThemeOption('verde', 'Verde', Color(0xFF236B38)),
  AppThemeOption('naranja', 'Ámbar', Color(0xFF8A5800)),
  AppThemeOption('morado', 'Morado', Color(0xFF5E3596)),
  AppThemeOption('coral', 'Coral', Color(0xFFA62C2B)),
  AppThemeOption('menta', 'Menta', Color(0xFF136966)),
];

/// Temas exclusivos para contraste alto (solo se muestran cuando contraste_alto
/// está activado). Cada uno mantiene su color de identidad con fondos claros y
/// bordes en negro puro para máxima legibilidad.
final highContrastThemes = [
  AppThemeOption(
    'hc_azul',
    'Contraste Azul',
    const Color(0xFF0D47A1),
    highContrastOnly: true,
    scheme: _highContrastScheme(
      primary: const Color(0xFF0D47A1),
      onPrimary: const Color(0xFFFFFFFF),
      secondaryContainer: const Color(0xFFE3F2FD),
    ),
  ),
  AppThemeOption(
    'hc_verde',
    'Contraste Verde',
    const Color(0xFF1B5E20),
    highContrastOnly: true,
    scheme: _highContrastScheme(
      primary: const Color(0xFF1B5E20),
      onPrimary: const Color(0xFFFFFFFF),
      secondaryContainer: const Color(0xFFE8F5E9),
    ),
  ),
  AppThemeOption(
    'hc_ambar',
    'Contraste Ámbar',
    const Color(0xFF6D4200),
    highContrastOnly: true,
    scheme: _highContrastScheme(
      primary: const Color(0xFF6D4200),
      onPrimary: const Color(0xFFFFFFFF),
      secondaryContainer: const Color(0xFFFFF8E1),
    ),
  ),
  AppThemeOption(
    'hc_morado',
    'Contraste Morado',
    const Color(0xFF4A148C),
    highContrastOnly: true,
    scheme: _highContrastScheme(
      primary: const Color(0xFF4A148C),
      onPrimary: const Color(0xFFFFFFFF),
      secondaryContainer: const Color(0xFFF3E5F5),
    ),
  ),
  AppThemeOption(
    'hc_coral',
    'Contraste Coral',
    const Color(0xFF8E1B1A),
    highContrastOnly: true,
    scheme: _highContrastScheme(
      primary: const Color(0xFF8E1B1A),
      onPrimary: const Color(0xFFFFFFFF),
      secondaryContainer: const Color(0xFFFBE9E7),
    ),
  ),
  AppThemeOption(
    'hc_menta',
    'Contraste Menta',
    const Color(0xFF004D40),
    highContrastOnly: true,
    scheme: _highContrastScheme(
      primary: const Color(0xFF004D40),
      onPrimary: const Color(0xFFFFFFFF),
      secondaryContainer: const Color(0xFFE0F2F1),
    ),
  ),
];

// Paletas calibradas con superficies suaves de color y bordes marcados.
final Map<String, ColorScheme> _customSchemes = {
  'azul': _pikminScheme(
    primary: const Color(0xFF1B5DA8),
    onPrimary: const Color(0xFFFFFFFF),
    primaryContainer: const Color(0xFFD6E7FA),
    onPrimaryContainer: const Color(0xFF102238),
    secondaryContainer: const Color(0xFFE7F1FC),
    onSecondaryContainer: const Color(0xFF102238),
    surface: const Color(0xFFEDF4FC),
    onSurface: const Color(0xFF102238),
    outlineVariant: const Color(0xFFA3C3E8),
  ),
  'verde': _pikminScheme(
    primary: const Color(0xFF236B38),
    onPrimary: const Color(0xFFFFFFFF),
    primaryContainer: const Color(0xFFDCEFD5),
    onPrimaryContainer: const Color(0xFF132618),
    secondaryContainer: const Color(0xFFEAF6E6),
    onSecondaryContainer: const Color(0xFF132618),
    surface: const Color(0xFFEFF8EB),
    onSurface: const Color(0xFF132618),
    outlineVariant: const Color(0xFFAAD09E),
  ),
  'naranja': _pikminScheme(
    primary: const Color(0xFF8A5800),
    onPrimary: const Color(0xFFFFFFFF),
    primaryContainer: const Color(0xFFFBE8B8),
    onPrimaryContainer: const Color(0xFF2B1D04),
    secondaryContainer: const Color(0xFFFEF3D6),
    onSecondaryContainer: const Color(0xFF2B1D04),
    surface: const Color(0xFFFAF3E3),
    onSurface: const Color(0xFF2B1D04),
    outlineVariant: const Color(0xFFE2C37B),
  ),
  'morado': _pikminScheme(
    primary: const Color(0xFF5E3596),
    onPrimary: const Color(0xFFFFFFFF),
    primaryContainer: const Color(0xFFE8DDF7),
    onPrimaryContainer: const Color(0xFF201233),
    secondaryContainer: const Color(0xFFF2ECFB),
    onSecondaryContainer: const Color(0xFF201233),
    surface: const Color(0xFFF4EFFB),
    onSurface: const Color(0xFF201233),
    outlineVariant: const Color(0xFFC5B1E6),
  ),
  'coral': _pikminScheme(
    primary: const Color(0xFFA62C2B),
    onPrimary: const Color(0xFFFFFFFF),
    primaryContainer: const Color(0xFFFADCD9),
    onPrimaryContainer: const Color(0xFF301111),
    secondaryContainer: const Color(0xFFFDEAE8),
    onSecondaryContainer: const Color(0xFF301111),
    surface: const Color(0xFFFAEEEC),
    onSurface: const Color(0xFF301111),
    outlineVariant: const Color(0xFFE3B1AC),
  ),
  'menta': _pikminScheme(
    primary: const Color(0xFF136966),
    onPrimary: const Color(0xFFFFFFFF),
    primaryContainer: const Color(0xFFD2F0EE),
    onPrimaryContainer: const Color(0xFF0E2625),
    secondaryContainer: const Color(0xFFE5F6F5),
    onSecondaryContainer: const Color(0xFF0E2625),
    surface: const Color(0xFFECF8F7),
    onSurface: const Color(0xFF0E2625),
    outlineVariant: const Color(0xFF9CD4D1),
  ),
};

/// Lista de temas disponible según si contraste_alto está activado o no.
List<AppThemeOption> themesForMode({required bool highContrast}) {
  return highContrast ? highContrastThemes : appThemes;
}

/// Resuelve el esquema de color de un tema según el modo de contraste.
ColorScheme schemeForTheme(
  AppThemeOption option, {
  required bool highContrast,
}) {
  if (highContrast) {
    if (option.scheme != null) return option.scheme!;
    final hcMatch = highContrastThemes.where((t) => t.id == option.id);
    if (hcMatch.isNotEmpty && hcMatch.first.scheme != null) {
      return hcMatch.first.scheme!;
    }
    return _highContrastScheme(
      primary: option.seed,
      onPrimary: const Color(0xFFFFFFFF),
      secondaryContainer: const Color(0xFFF0F0F0),
    );
  }

  return option.scheme ??
      _customSchemes[option.id] ??
      ColorScheme.fromSeed(seedColor: option.seed);
}

/// Tema por defecto según el modo (normal o contraste alto).
AppThemeOption defaultThemeForMode({required bool highContrast}) {
  return highContrast ? highContrastThemes.first : appThemes.first;
}

/// Tema normal por defecto.
final defaultAppTheme = appThemes.first;

/// Busca un tema por su id. Si es null o no pertenece al modo actual, devuelve
/// el tema por defecto correspondiente para no romper la selección.
AppThemeOption themeById(String? id, {bool highContrast = false}) {
  final pool = themesForMode(highContrast: highContrast);
  return pool.firstWhere(
    (t) => t.id == id,
    orElse: () => defaultThemeForMode(highContrast: highContrast),
  );
}

// endregion
