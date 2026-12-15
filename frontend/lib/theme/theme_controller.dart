import 'package:flutter/material.dart';

// region Controlador de tema

/// Ajustes con tema estético que luego el usuario puede cambiar si quiere.
class ThemeController extends ChangeNotifier {
  Color _seed = const Color(0xFF1B5DA8);
  ColorScheme? _scheme;
  double _textScale = 1.0;
  bool _animations = true;
  bool _highContrast = false;

  Color get seed => _seed;
  ColorScheme? get scheme => _scheme;
  double get textScale => _textScale;
  bool get animations => _animations;
  bool get highContrast => _highContrast;

  void setSeed(Color value) {
    _seed = value;
    _scheme = null;
    notifyListeners();
  }

  void setScheme(ColorScheme? value) {
    _scheme = value;
    if (value != null) _seed = value.primary;
    notifyListeners();
  }

  void setTextScale(double value) {
    _textScale = value;
    notifyListeners();
  }

  void setAnimations(bool value) {
    _animations = value;
    notifyListeners();
  }

  void setHighContrast(bool value) {
    _highContrast = value;
    notifyListeners();
  }

  // Aplica negrita a los estilos del tema cuando el contraste alto está activo.
  TextTheme _buildTextTheme(ColorScheme colorScheme) {
    final base = Typography.blackMountainView.apply(
      bodyColor: colorScheme.onSurface,
      displayColor: colorScheme.onSurface,
    );
    if (!_highContrast) return base;

    return base.copyWith(
      displayLarge: base.displayLarge?.copyWith(fontWeight: FontWeight.w700),
      displayMedium: base.displayMedium?.copyWith(fontWeight: FontWeight.w700),
      displaySmall: base.displaySmall?.copyWith(fontWeight: FontWeight.w700),
      headlineLarge: base.headlineLarge?.copyWith(fontWeight: FontWeight.w700),
      headlineMedium: base.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
      headlineSmall: base.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      bodyLarge: base.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
      bodyMedium: base.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
      bodySmall: base.bodySmall?.copyWith(fontWeight: FontWeight.w700),
      labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      labelMedium: base.labelMedium?.copyWith(fontWeight: FontWeight.w700),
      labelSmall: base.labelSmall?.copyWith(fontWeight: FontWeight.w700),
    );
  }

  ThemeData get theme {
    final resolvedScheme = _scheme ?? ColorScheme.fromSeed(seedColor: _seed);
    const radius = BorderRadius.all(Radius.circular(16));
    final borderWidth = _highContrast ? 2.5 : 1.5;

    return ThemeData(
      useMaterial3: true,
      colorScheme: resolvedScheme,
      scaffoldBackgroundColor: resolvedScheme.surface,
      textTheme: _buildTextTheme(resolvedScheme),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(120, 56),
          textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(56, 56),
          textStyle: const TextStyle(fontSize: 18),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _highContrast
            ? resolvedScheme.surface
            : resolvedScheme.primaryContainer.withAlpha(90),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: _highContrast
              ? BorderSide(color: resolvedScheme.outline, width: borderWidth)
              : BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: _highContrast
              ? BorderSide(color: resolvedScheme.outline, width: borderWidth)
              : BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: resolvedScheme.primary, width: 3),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: resolvedScheme.error, width: 2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: resolvedScheme.error, width: 3),
        ),
      ),
    );
  }
}

// endregion