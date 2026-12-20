import 'package:flutter_test/flutter_test.dart';
import 'package:mai/models/app_user.dart';

void main() {
  group('UserRole', () {
    test('expone apiName y label para cada rol', () {
      expect(UserRole.admin.apiName, 'Admin');
      expect(UserRole.admin.label, 'Administradora');
      expect(UserRole.student.apiName, 'Alumno');
      expect(UserRole.student.label, 'Alumno');
      expect(UserRole.teacher.apiName, 'Profesor');
      expect(UserRole.teacher.label, 'Profesor');
      expect(UserRole.family.apiName, 'Familiar');
      expect(UserRole.family.label, 'Familiar');
    });

    test('fromApi convierte los nombres de la API', () {
      expect(UserRole.fromApi('Admin'), UserRole.admin);
      expect(UserRole.fromApi('Alumno'), UserRole.student);
      expect(UserRole.fromApi('Profesor'), UserRole.teacher);
      expect(UserRole.fromApi('Familiar'), UserRole.family);
    });

    test('fromApi usa Alumno para valores desconocidos', () {
      expect(UserRole.fromApi(''), UserRole.student);
      expect(UserRole.fromApi('otro'), UserRole.student);
      expect(UserRole.fromApi('admin'), UserRole.student);
    });

    test('isTutor es true solo para Profesor y Familiar', () {
      expect(UserRole.admin.isTutor, isFalse);
      expect(UserRole.student.isTutor, isFalse);
      expect(UserRole.teacher.isTutor, isTrue);
      expect(UserRole.family.isTutor, isTrue);
    });
  });

  group('AppUser', () {
    test('fromJson lee id, username, rol y clases', () {
      final user = AppUser.fromJson({
        'id': 'u1',
        'username': 'ana',
        'role': 'Profesor',
        'classes': ['1A', ' 2B ', ''],
      });

      expect(user.id, 'u1');
      expect(user.username, 'ana');
      expect(user.role, UserRole.teacher);
      expect(user.classes, ['1A', '2B']);
    });

    test('fromJson tolera classes ausente, null o no-lista', () {
      final sinClases = AppUser.fromJson({
        'id': 'u1',
        'username': 'ana',
        'role': 'Alumno',
      });
      expect(sinClases.classes, isEmpty);

      final nullClases = AppUser.fromJson({
        'id': 'u1',
        'username': 'ana',
        'role': 'Alumno',
        'classes': null,
      });
      expect(nullClases.classes, isEmpty);

      final stringClases = AppUser.fromJson({
        'id': 'u1',
        'username': 'ana',
        'role': 'Alumno',
        'classes': '1A',
      });
      expect(stringClases.classes, isEmpty);
    });

    test('fromJson convierte a texto y recorta cada clase', () {
      final user = AppUser.fromJson({
        'id': 'u1',
        'username': 'ana',
        'role': 'Alumno',
        'classes': [1, ' 1A', '   ', null],
      });

      expect(user.classes, ['1', '1A', 'null']);
    });

    test('fromJson usa Alumno si el rol no se reconoce', () {
      final user = AppUser.fromJson({
        'id': 'u1',
        'username': 'ana',
        'role': 'Desconocido',
      });
      expect(user.role, UserRole.student);
    });

    test('roleLabel devuelve la etiqueta visible del rol', () {
      const admin = AppUser(
        id: 'a',
        username: 'admin',
        role: UserRole.admin,
      );
      const family = AppUser(
        id: 'f',
        username: 'fam',
        role: UserRole.family,
      );

      expect(admin.roleLabel, 'Administradora');
      expect(family.roleLabel, 'Familiar');
    });

    test('filterKeys incluye rol, Tutor si aplica y clases', () {
      const admin = AppUser(
        id: 'a',
        username: 'admin',
        role: UserRole.admin,
        classes: ['1A'],
      );
      expect(admin.filterKeys, {'Administradora', '1A'});

      const teacher = AppUser(
        id: 't',
        username: 'profe',
        role: UserRole.teacher,
        classes: ['2B'],
      );
      expect(teacher.filterKeys, {'Profesor', 'Tutor', '2B'});

      const family = AppUser(
        id: 'f',
        username: 'fam',
        role: UserRole.family,
      );
      expect(family.filterKeys, {'Familiar', 'Tutor'});

      const student = AppUser(
        id: 's',
        username: 'alum',
        role: UserRole.student,
      );
      expect(student.filterKeys, {'Alumno'});
    });
  });
}
