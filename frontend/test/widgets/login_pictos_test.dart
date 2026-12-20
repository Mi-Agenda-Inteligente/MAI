import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mai/widgets/login_pictos.dart';

void main() {
  group('Catálogo de login', () {
    test('hay 298 pictogramas y cada uno tiene etiqueta y texto', () {
      expect(loginPictos, hasLength(298));
      for (final p in loginPictos) {
        expect(p.label.trim(), isNotEmpty);
        expect(p.text, isNotEmpty);
        expect(p.keyword, isNotEmpty);
      }
    });

    test('no hay etiquetas, textos ni IDs fijados duplicados', () {
      expect(
        loginPictos.map((p) => p.label).toSet().length,
        loginPictos.length,
      );
      expect(loginPictos.map((p) => p.text).toSet().length, loginPictos.length);
      final ids = loginPictos.where((p) => p.id != null).map((p) => p.id!);
      expect(ids.toSet().length, ids.length);
    });

    test('los textos se normalizan a minúsculas sin tildes ni espacios', () {
      final pinguino = loginPictos.firstWhere((p) => p.label == 'Pingüino');
      expect(pinguino.text, 'pinguino');
      for (final p in loginPictos) {
        expect(p.text, p.text.toLowerCase());
        expect(p.text.contains(' '), isFalse);
      }
    });

    test('las categorías tienen nombres, iconos e imágenes válidas', () {
      expect(loginCategories, hasLength(11));
      expect(loginCategories.map((c) => c.name).toSet().length, 11);
      for (final c in loginCategories) {
        expect(c.name.trim(), isNotEmpty);
        expect(c.pictos, isNotEmpty);
      }
      expect(
        loginCategoryStarts,
        hasLength(loginCategories.length),
      );
      expect(loginCategoryStarts.first, 0);
      expect(loginCategoryStarts.last, lessThan(loginPictos.length));
    });

    test('loginCategoryStarts y loginCategoryOf coinciden con las categorías',
        () {
      for (var c = 0; c < loginCategories.length; c++) {
        final start = loginCategoryStarts[c];
        final end = start + loginCategories[c].pictos.length;
        expect(loginCategoryOf(start), c);
        expect(loginCategoryOf(end - 1), c);
      }
      expect(loginCategoryOf(0), 0);
      expect(
        loginCategoryOf(loginPictos.length - 1),
        loginCategories.length - 1,
      );
    });

    test('cada pictograma aparece en la categoría que le corresponde', () {
      for (var c = 0; c < loginCategories.length; c++) {
        final start = loginCategoryStarts[c];
        for (var i = 0; i < loginCategories[c].pictos.length; i++) {
          expect(loginPictos[start + i], same(loginCategories[c].pictos[i]));
        }
      }
    });

    test('loginTextOf traduce posiciones y une con el separador', () {
      final perro = loginPictos.indexWhere((p) => p.label == 'Perro');
      final gato = loginPictos.indexWhere((p) => p.label == 'Gato');
      expect(loginTextOf([perro]), 'perro');
      expect(loginTextOf([perro, gato]), 'perro-gato');
      expect(loginTextOf([]), '');
      expect(loginPictoSeparator, '-');
      expect(loginPictoLength, 1);
    });

    test('LoginPicto construye URL de ARASAAC y keyword', () {
      const withKeyword = LoginPicto('Perro', 'perro', search: 'can');
      expect(withKeyword.keyword, 'can');
      const withoutKeyword = LoginPicto('Gato', 'gato');
      expect(withoutKeyword.keyword, 'gato');
      expect(
        LoginPicto.urlFor(7114),
        'https://api.arasaac.org/v1/pictograms/7114?download=false',
      );
    });
  });
}
