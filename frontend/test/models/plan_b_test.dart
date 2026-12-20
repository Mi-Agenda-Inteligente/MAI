import 'package:flutter_test/flutter_test.dart';
import 'package:mai/models/plan_b.dart';

void main() {
  group('PlanB.fromJson', () {
    test('lee y recorta todos los campos', () {
      final plan = PlanB.fromJson({
        'id': 7,
        'nombre': '  Plan tranquilo  ',
        'descripcion': '  Ir al patio  ',
        'pictogramas': [1, 2, 'x', 3.7],
      });

      expect(plan.id, 7);
      expect(plan.nombre, 'Plan tranquilo');
      expect(plan.descripcion, 'Ir al patio');
      expect(plan.pictogramas, [1, 2, 3]);
    });

    test('tolera campos opcionales ausentes o inválidos', () {
      final plan = PlanB.fromJson({'id': 3.0});

      expect(plan.id, 3);
      expect(plan.nombre, '');
      expect(plan.descripcion, '');
      expect(plan.pictogramas, isEmpty);

      final otro = PlanB.fromJson({
        'id': 4,
        'nombre': null,
        'descripcion': null,
        'pictogramas': 'no-lista',
      });
      expect(otro.nombre, '');
      expect(otro.descripcion, '');
      expect(otro.pictogramas, isEmpty);
    });

    test('constructor por defecto deja descripción y pictos vacíos', () {
      const plan = PlanB(id: 1, nombre: 'Plan');
      expect(plan.descripcion, '');
      expect(plan.pictogramas, isEmpty);
    });
  });
}
