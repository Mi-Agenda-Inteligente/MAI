import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mai/api/api_client.dart';
import 'package:mai/models/app_user.dart';
import 'package:mai/state/session.dart';
import 'package:mai/utils/class_utils.dart';

import '../helpers/fakes.dart';

void main() {
  group('Comparación y pertenencia a clases', () {
    test('classKey normaliza null, espacios y mayúsculas', () {
      expect(classKey(null), '');
      expect(classKey('   '), '');
      expect(classKey(' 1A '), '1a');
      expect(classKey('1a'), '1a');
    });

    test('inClass compara sin mayúsculas ni espacios y evita nombres vacíos', () {
      const user = AppUser(
        id: 'u1',
        username: 'ana',
        role: UserRole.student,
        classes: [' 1A ', '2B'],
      );

      expect(inClass(user, '1a'), isTrue);
      expect(inClass(user, ' 2b '), isTrue);
      expect(inClass(user, '3C'), isFalse);
      expect(inClass(user, ''), isFalse);
      expect(inClass(user, null), isFalse);
    });
  });

  group('groupClasses', () {
    test('agrupa alumnos por nombre normalizado y ordena las clases', () {
      const a = AppUser(
        id: 'a',
        username: 'ana',
        role: UserRole.student,
        classes: ['2B', '1A'],
      );
      const b = AppUser(
        id: 'b',
        username: 'bea',
        role: UserRole.student,
        classes: [' 1a '],
      );
      const c = AppUser(
        id: 'c',
        username: 'carla',
        role: UserRole.student,
        classes: [''],
      );
      const d = AppUser(
        id: 'd',
        username: 'dani',
        role: UserRole.student,
      );

      final classes = groupClasses([a, b, c, d]);

      expect(classes.map((e) => e.name), ['2B', '1A']..sort((x, y) => x.toLowerCase().compareTo(y.toLowerCase())));
      expect(classes.map((e) => e.name), ['1A', '2B']);
      final first = classes.firstWhere((c) => c.name == '2B');
      expect(first.students, [a]);
      final second = classes.firstWhere((c) => c.name.toLowerCase() == '1a');
      expect(second.students.map((s) => s.id), ['a', 'b']);
    });

    test('toma el nombre con el formato del primer alumno encontrado', () {
      const a = AppUser(
        id: 'a',
        username: 'ana',
        role: UserRole.student,
        classes: ['  1A  '],
      );
      const b = AppUser(
        id: 'b',
        username: 'bea',
        role: UserRole.student,
        classes: ['1a'],
      );

      final classes = groupClasses([a, b]);
      expect(classes, hasLength(1));
      expect(classes.single.name, '1A');
      expect(classes.single.students, [a, b]);
    });
  });

  group('buildClasses', () {
    test('crea todas las clases con id y reparte alumnos y profesores', () {
      const studentA = AppUser(
        id: 's1',
        username: 'ana',
        role: UserRole.student,
        classes: ['1A', 'Sin clase'],
      );
      const studentB = AppUser(
        id: 's2',
        username: 'bea',
        role: UserRole.student,
        classes: ['1a'],
      );
      const teacher = AppUser(
        id: 't1',
        username: 'profe',
        role: UserRole.teacher,
        classes: ['2B'],
      );

      final classes = buildClasses(
        [
          {'id': 2, 'nombre': ' 2B '},
          {'id': 1, 'nombre': '1A'},
          {'id': 3, 'nombre': 'Vacía'},
        ],
        [studentA, studentB],
        [teacher],
      );

      expect(classes.map((c) => c.name), ['1A', '2B', 'Vacía']);
      expect(classes[0].id, 1);
      expect(classes[0].students.map((s) => s.id), ['s1', 's2']);
      expect(classes[0].teachers, isEmpty);
      expect(classes[1].id, 2);
      expect(classes[1].students, isEmpty);
      expect(classes[1].teachers, [teacher]);
      expect(classes[2].students, isEmpty);
    });

    test('deduplica miembros y tolera listas vacías', () {
      const student = AppUser(
        id: 's1',
        username: 'ana',
        role: UserRole.student,
        classes: ['1A', ' 1a '],
      );

      final classes = buildClasses(
        [
          {'id': 1, 'nombre': '1A'},
        ],
        [student, student],
        [student],
      );

      expect(classes.single.students, [student]);
      expect(classes.single.teachers, [student]);
      expect(buildClasses([], []), isEmpty);
    });
  });

  group('Carga de usuarios', () {
    test('loadAllStudents usa GET /alum para tutores y ordena por nombre', () async {
      final api = FakeApiClient();
      api.students = [
        userJson(id: 's2', username: 'Zoe', role: 'Alumno'),
        userJson(id: 's1', username: 'ana', role: 'Alumno'),
        userJson(id: 's3', username: 'otro', role: 'Profesor'),
      ];
      final session = await loggedSession(
        api,
        user: userJson(id: 't1', username: 'profe', role: 'Profesor'),
      );

      final students = await loadAllStudents(session);

      expect(api.calls, contains('getStudents'));
      expect(api.calls.where((c) => c.startsWith('getUsers:')), isEmpty);
      expect(students.map((s) => s.username), ['ana', 'Zoe']);
    });

    test('loadAllStudents usa GET /users?role=Alumno para la administradora', () async {
      final api = FakeApiClient();
      final admin = userJson(id: 'a1', username: 'admin', role: 'Admin');
      api.users = [
        admin,
        userJson(id: 's2', username: 'Zoe', role: 'Alumno'),
        userJson(id: 's1', username: 'ana', role: 'Alumno'),
        userJson(id: 't1', username: 'profe', role: 'Profesor'),
      ];
      final session = await loggedSession(api, user: admin);

      final students = await loadAllStudents(session);

      expect(api.calls, contains('getUsers:username=null,role=Alumno'));
      expect(students.map((s) => s.username), ['ana', 'Zoe']);
    });

    test('loadAllTeachers consulta el rol Profesor, filtra y ordena', () async {
      final api = FakeApiClient();
      api.users = [
        userJson(id: 't2', username: 'Zoe', role: 'Profesor'),
        userJson(id: 's1', username: 'ana', role: 'Alumno'),
        userJson(id: 't1', username: 'bea', role: 'Profesor'),
      ];
      final session = await loggedSession(
        api,
        user: userJson(id: 'a1', username: 'admin', role: 'Admin'),
      );

      final teachers = await loadAllTeachers(session);

      expect(api.calls, contains('getUsers:username=null,role=Profesor'));
      expect(teachers.map((t) => t.username), ['bea', 'Zoe']);
    });
  });

  group('runBatch', () {
    test('procesa todos los elementos y separa éxitos y fallos', () async {
      final processed = <int>[];
      final result = await runBatch<int>(
        [1, 2, 3, 4, 5, 6],
        (item) async {
          await Future<void>.delayed(const Duration(milliseconds: 1));
          processed.add(item);
          if (item.isEven) throw StateError('fallo $item');
        },
        limit: 2,
      );

      expect(processed..sort(), [1, 2, 3, 4, 5, 6]);
      expect(result.ok..sort(), [1, 3, 5]);
      expect(
        result.failed.map((f) => f.item).toList()..sort(),
        [2, 4, 6],
      );
      expect(
        result.failed.every((f) => f.error is StateError),
        isTrue,
      );
    });

    test('respeta el límite de tareas concurrentes', () async {
      var active = 0;
      var maxActive = 0;
      await runBatch<int>(
        List.generate(12, (i) => i),
        (item) async {
          active++;
          if (active > maxActive) maxActive = active;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          active--;
        },
        limit: 3,
      );

      expect(maxActive, lessThanOrEqualTo(3));
      expect(maxActive, greaterThan(1));
    });

    test('con lista vacía devuelve resultado vacío', () async {
      final result = await runBatch<int>([], (_) async {});
      expect(result.ok, isEmpty);
      expect(result.failed, isEmpty);
    });
  });

  test('BatchFailure expone item y error', () {
    final failure = BatchFailure<String>('x', ApiException('boom'));
    expect(failure.item, 'x');
    expect(failure.error, isA<ApiException>());
  });
}
