import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mai/theme/theme_controller.dart';

void main() {
  test('valores iniciales del ThemeController', () {
    final controller = ThemeController();

    expect(controller.seed, const Color(0xFF1B5DA8));
    expect(controller.scheme, isNull);
    expect(controller.textScale, 1.0);
    expect(controller.animations, isTrue);
    expect(controller.highContrast, isFalse);
  });

  test('setters actualizan el estado y notifican', () {
    final controller = ThemeController();
    var notifications = 0;
    controller.addListener(() => notifications++);

    controller.setSeed(const Color(0xFF112233));
    expect(controller.seed, const Color(0xFF112233));
    expect(controller.scheme, isNull);

    const customScheme = ColorScheme.light(primary: Color(0xFF445566));
    controller.setScheme(customScheme);
    expect(controller.scheme, same(customScheme));
    expect(controller.seed, const Color(0xFF445566));

    controller.setScheme(null);
    expect(controller.scheme, isNull);
    expect(controller.seed, const Color(0xFF445566));

    controller.setTextScale(1.3);
    expect(controller.textScale, 1.3);

    controller.setAnimations(false);
    expect(controller.animations, isFalse);

    controller.setHighContrast(true);
    expect(controller.highContrast, isTrue);

    expect(notifications, 6);
  });

  test('theme usa el seed y valores normales por defecto', () {
    final controller = ThemeController();
    final theme = controller.theme;

    expect(theme.useMaterial3, isTrue);
    expect(
      theme.colorScheme.primary,
      isNot(const Color(0xFF000000)),
    );
    expect(theme.filledButtonTheme.style?.minimumSize?.resolve({}), const Size(120, 56));
    expect(
      theme.filledButtonTheme.style?.shape?.resolve({}),
      isA<RoundedRectangleBorder>(),
    );
    expect(theme.textTheme.bodyMedium?.fontWeight, isNot(FontWeight.w700));
    final border = theme.inputDecorationTheme.border! as OutlineInputBorder;
    expect(border.borderSide.style, BorderStyle.none);
  });

  test('theme con contraste alto aplica estilos reforzados', () {
    final controller = ThemeController()..setHighContrast(true);
    final theme = controller.theme;

    expect(controller.highContrast, isTrue);
    expect(theme.textTheme.displayLarge?.fontWeight, FontWeight.w700);
    expect(theme.textTheme.headlineSmall?.fontWeight, FontWeight.w700);
    expect(theme.textTheme.bodyLarge?.fontWeight, FontWeight.w700);
    expect(theme.textTheme.labelSmall?.fontWeight, FontWeight.w700);

    final border = theme.inputDecorationTheme.border! as OutlineInputBorder;
    expect(border.borderSide.style, BorderStyle.solid);
    expect(border.borderSide.width, 2.5);
    expect(theme.inputDecorationTheme.fillColor, theme.colorScheme.surface);
  });

  test('theme respeta un ColorScheme personalizado', () {
    final controller = ThemeController();
    const scheme = ColorScheme.light(primary: Color(0xFFAA0000));
    controller.setScheme(scheme);
    final theme = controller.theme;

    expect(theme.colorScheme.primary, const Color(0xFFAA0000));
    expect(theme.inputDecorationTheme.focusedBorder, isA<OutlineInputBorder>());
    final focused = theme.inputDecorationTheme.focusedBorder! as OutlineInputBorder;
    expect(focused.borderSide.width, 3);
    expect(focused.borderSide.color, const Color(0xFFAA0000));
  });
}
