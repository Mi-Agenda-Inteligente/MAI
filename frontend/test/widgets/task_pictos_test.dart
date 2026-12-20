import 'package:flutter_test/flutter_test.dart';
import 'package:mai/widgets/task_pictos.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Catálogo de tareas', () {
    test('hay 11 categorías con pictogramas y nombres únicos', () {
      expect(taskCategories, hasLength(11));
      expect(taskCategories.map((c) => c.name).toSet().length, 11);
      for (final category in taskCategories) {
        expect(category.name.trim(), isNotEmpty);
        expect(category.pictos, isNotEmpty);
      }
    });

    test('la suma de pictogramas es 298 y sus etiquetas son únicas', () {
      final all = taskCategories.expand((c) => c.pictos).toList();
      expect(all, hasLength(298));
      expect(all.map((p) => p.label).toSet().length, all.length);
      expect(all.every((p) => p.label.trim().isNotEmpty), isTrue);
      expect(all.every((p) => p.keyword.isNotEmpty), isTrue);
    });

    test('IDs fijados a mano no se repiten', () {
      final fixed = taskCategories
          .expand((c) => c.pictos)
          .where((p) => p.id != null)
          .map((p) => p.id!)
          .toList();
      expect(fixed.toSet().length, fixed.length);
    });

    test('TaskPicto resuelve keyword y URL', () {
      const sinBusqueda = TaskPicto('Perro');
      expect(sinBusqueda.keyword, 'perro');
      const conBusqueda = TaskPicto('Perro', search: 'can');
      expect(conBusqueda.keyword, 'can');
      expect(
        TaskPicto.urlFor(42),
        'https://api.arasaac.org/v1/pictograms/42?download=false',
      );
    });

    test('resolveId devuelve el ID fijado sin consultar la red', () async {
      const picto = TaskPicto('Prueba', id: 1234);
      expect(await picto.resolveId(), 1234);
    });

    test('TaskArasaacIds.of devuelve null si la red falla', () async {
      final id = await TaskArasaacIds.of('palabra que no existe en test');
      expect(id, isNull);
    });
  });
}
