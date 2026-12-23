import 'package:flutter_test/flutter_test.dart';
import 'package:mai/models/accessibility_personalization_options.dart';

void main() {
  group('AccessibilityKind y AccessibilityValue', () {
    test('etiquetas de cada tipo', () {
      expect(AccessibilityKind.ability.yesLabel, 'Avanzado');
      expect(AccessibilityKind.ability.noLabel, 'Básico');
      expect(AccessibilityKind.yesNo.yesLabel, 'Sí');
      expect(AccessibilityKind.yesNo.noLabel, 'No');
    });

    test('labelFor usa el tipo indicado', () {
      expect(
        AccessibilityValue.empty.labelFor(AccessibilityKind.ability),
        'Elegir...',
      );
      expect(
        AccessibilityValue.yes.labelFor(AccessibilityKind.ability),
        'Avanzado',
      );
      expect(
        AccessibilityValue.no.labelFor(AccessibilityKind.yesNo),
        'No',
      );
    });

    test('apiValue y fromApi hacen la conversión', () {
      expect(AccessibilityValue.empty.apiValue, isNull);
      expect(AccessibilityValue.yes.apiValue, isTrue);
      expect(AccessibilityValue.no.apiValue, isFalse);

      expect(AccessibilityValue.fromApi(null), AccessibilityValue.empty);
      expect(AccessibilityValue.fromApi(true), AccessibilityValue.yes);
      expect(AccessibilityValue.fromApi(false), AccessibilityValue.no);
    });
  });

  group('Catálogo de opciones', () {
    test('accesibilidad tiene las claves esperadas y todas se envían a la API', () {
      expect(
        accessibilityOptions.map((o) => o.key),
        [
          'independencia',
          'menos_estimulos',
          'alumno_pictogramas',
          'contraste_alto',
        ],
      );
      expect(accessibilityOptions.every((o) => o.inApi), isTrue);
      expect(
        accessibilityOptions
            .firstWhere((o) => o.key == 'independencia')
            .kind,
        AccessibilityKind.ability,
      );
      expect(
        accessibilityOptions
            .firstWhere((o) => o.key == 'menos_estimulos')
            .kind,
        AccessibilityKind.yesNo,
      );
    });

    test('personalización tiene las claves y constantes esperadas', () {
      expect(
        personalizationOptions.map((o) => o.key),
        [confettiKey, largeTextKey, themeKey, remindersKey],
      );
      expect(
        {
          confettiKey,
          largeTextKey,
          themeKey,
          remindersKey,
        },
        {'confeti', 'tamano_letra', 'tema', 'recordatorio'},
      );
      expect(largeTextScale, 1.3);
    });

    test('definiciones tienen etiqueta y descripción no vacías', () {
      for (final option in [...accessibilityOptions, ...personalizationOptions]) {
        expect(option.label.trim(), isNotEmpty);
        expect(option.description.trim(), isNotEmpty);
      }
    });
  });

  group('Conversión JSON', () {
    test('accessibilityToApi ignora Vacío y claves desconocidas', () {
      final result = accessibilityToApi({
        'independencia': AccessibilityValue.yes,
        'menos_estimulos': AccessibilityValue.no,
        'alumno_pictogramas': AccessibilityValue.empty,
        'contraste_alto': AccessibilityValue.yes,
        'otra': AccessibilityValue.yes,
      });

      expect(result, {
        'independencia': true,
        'menos_estimulos': false,
        'contraste_alto': true,
      });
    });

    test('splitOptionsForApi separa accesibilidad y personalización', () {
      final parts = splitOptionsForApi({
        'independencia': true,
        'confeti': false,
        'tema': 'verde',
        'recordatorio': true,
        'desconocida': 42,
      });

      expect(parts.accessibility, {'independencia': true, 'desconocida': 42});
      expect(parts.personalization, {
        'confeti': false,
        'tema': 'verde',
        'recordatorio': true,
      });
    });

    test('splitOptionsForApi con mapa vacío devuelve objetos vacíos', () {
      final parts = splitOptionsForApi({});
      expect(parts.accessibility, isEmpty);
      expect(parts.personalization, isEmpty);
    });

    test('accessibilityFromApi convierte booleanos y deja Vacío si falta', () {
      final values = accessibilityFromApi({
        'independencia': true,
        'menos_estimulos': false,
        'contraste_alto': 'no',
      });

      expect(values['independencia'], AccessibilityValue.yes);
      expect(values['menos_estimulos'], AccessibilityValue.no);
      expect(values['alumno_pictogramas'], AccessibilityValue.empty);
      expect(values['contraste_alto'], AccessibilityValue.empty);
    });

    test('accessibilityFromApi con null devuelve todo Vacío', () {
      final values = accessibilityFromApi(null);
      expect(values.length, accessibilityOptions.length);
      expect(
        values.values.every((v) => v == AccessibilityValue.empty),
        isTrue,
      );
    });

    test('personalizationFromApi lee el objeto correcto y prioriza personalización', () {
      final values = personalizationFromApi({
        'opciones_personalizacion': {
          'confeti': true,
          'tamano_letra': 'sí',
          'tema': 'verde',
          'recordatorio': false,
        },
        'opciones_accesibilidad': {
          'confeti': false,
          'tamano_letra': true,
          'tema': 'azul',
          'recordatorio': true,
        },
      });

      expect(values, {
        'confeti': true,
        'tamano_letra': true,
        'tema': 'verde',
        'recordatorio': false,
      });
    });

    test('personalizationFromApi usa fallback de accesibilidad y descarta vacíos/tipos malos', () {
      final values = personalizationFromApi({
        'opciones_accesibilidad': {
          'confeti': false,
          'tamano_letra': 1,
          'tema': '',
          'recordatorio': true,
        },
      });

      expect(values, {'confeti': false, 'recordatorio': true});

      expect(personalizationFromApi(null), isEmpty);
      expect(
        personalizationFromApi({'opciones_personalizacion': 'no-mapa'}),
        isEmpty,
      );
    });
  });

  test('PersonalizationArgs conserva sus campos', () async {
    var called = false;
    final args = PersonalizationArgs(
      username: 'ana',
      confirmLabel: 'Guardar',
      initialPersonalization: const {'confeti': true},
      lessStimuli: true,
      highContrast: false,
      onConfirm: (options) async {
        called = true;
        expect(options, {'confeti': true});
      },
    );

    expect(args.username, 'ana');
    expect(args.confirmLabel, 'Guardar');
    expect(args.initialPersonalization, {'confeti': true});
    expect(args.lessStimuli, isTrue);
    expect(args.highContrast, isFalse);
    await args.onConfirm(args.initialPersonalization!);
    expect(called, isTrue);
  });
}
