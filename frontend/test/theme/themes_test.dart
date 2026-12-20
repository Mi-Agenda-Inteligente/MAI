import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mai/theme/app_themes.dart';

void main() {
  test('temas normales tienen ids únicos y paletas', () {
    expect(appThemes.map((t) => t.id), [
      'azul',
      'verde',
      'naranja',
      'morado',
      'coral',
      'menta',
    ]);
    expect(appThemes.map((t) => t.id).toSet().length, appThemes.length);
    expect(appThemes.every((t) => !t.highContrastOnly), isTrue);
    expect(appThemes.every((t) => t.label.trim().isNotEmpty), isTrue);
  });

  test('temas de contraste alto son exclusivos y con esquema', () {
    expect(highContrastThemes, hasLength(6));
    expect(highContrastThemes.every((t) => t.highContrastOnly), isTrue);
    expect(highContrastThemes.every((t) => t.scheme != null), isTrue);
    expect(
      highContrastThemes.map((t) => t.id).toSet().length,
      highContrastThemes.length,
    );
  });

  test('themesForMode devuelve el conjunto que corresponde', () {
    expect(themesForMode(highContrast: false), same(appThemes));
    expect(themesForMode(highContrast: true), same(highContrastThemes));
  });

  test('defaultThemeForMode y defaultAppTheme', () {
    expect(defaultThemeForMode(highContrast: false), appThemes.first);
    expect(defaultThemeForMode(highContrast: true), highContrastThemes.first);
    expect(defaultAppTheme, appThemes.first);
    expect(defaultAppTheme.id, 'azul');
  });

  test('themeById encuentra IDs válidos del modo', () {
    final verde = themeById('verde');
    expect(verde.id, 'verde');
    expect(verde.label, 'Verde');

    final hc = themeById('hc_coral', highContrast: true);
    expect(hc.id, 'hc_coral');
    expect(hc.highContrastOnly, isTrue);
  });

  test('themeById cae al tema por defecto si no existe o no es del modo', () {
    expect(themeById(null).id, 'azul');
    expect(themeById('desconocido').id, 'azul');
    expect(themeById('hc_azul').id, 'azul');
    expect(themeById('verde', highContrast: true).id, 'hc_azul');
    expect(themeById(null, highContrast: true).id, 'hc_azul');
  });

  test('schemeForTheme devuelve el esquema normal personalizado', () {
    final azul = appThemes.first;
    final scheme = schemeForTheme(azul, highContrast: false);

    expect(scheme.brightness, Brightness.light);
    expect(scheme.primary, const Color(0xFF1B5DA8));
    expect(scheme.surface, const Color(0xFFEDF4FC));
    expect(scheme.outline, const Color(0xFF102238));
  });

  test('schemeForTheme devuelve el esquema de contraste alto', () {
    final hcAzul = highContrastThemes.first;
    final scheme = schemeForTheme(hcAzul, highContrast: true);

    expect(scheme.primary, const Color(0xFF0D47A1));
    expect(scheme.surface, const Color(0xFFFFFFFF));
    expect(scheme.outline, const Color(0xFF000000));
    expect(scheme.secondaryContainer, const Color(0xFFE3F2FD));
  });

  test('schemeForTheme con contraste alto y tema normal genera esquema HC', () {
    final scheme = schemeForTheme(appThemes[1], highContrast: true);

    expect(scheme.primary, appThemes[1].seed);
    expect(scheme.surface, const Color(0xFFFFFFFF));
    expect(scheme.outline, const Color(0xFF000000));
    expect(scheme.secondaryContainer, const Color(0xFFF0F0F0));
  });

  test('schemeForTheme con tema sin esquema propio usa ColorScheme.fromSeed', () {
    const custom = AppThemeOption('custom', 'Custom', Color(0xFF123456));
    final scheme = schemeForTheme(custom, highContrast: false);

    expect(scheme.primary, isNot(const Color(0xFF123456)));
    expect(scheme.brightness, Brightness.light);
  });
}
