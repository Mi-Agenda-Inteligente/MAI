import 'package:flutter_test/flutter_test.dart';
import 'package:mai/api/api_client.dart';
import 'package:mai/models/app_user.dart';
import 'package:mai/state/session.dart';

import '../helpers/fakes.dart';

void main() {
  test('estado inicial sin sesión', () {
    final session = Session(FakeApiClient());

    expect(session.loggedIn, isFalse);
    expect(session.user, isNull);
    expect(session.displayName, '');
    expect(session.isAdmin, isFalse);
    expect(session.isTutor, isFalse);
    expect(session.isTeacher, isFalse);
    expect(session.isStaff, isFalse);
    expect(session.isCapable, isFalse);
    expect(session.lessStimuli, isFalse);
    expect(session.highContrast, isFalse);
    expect(session.largeText, isFalse);
    expect(session.reminders, isTrue);
    expect(session.themeId, isNull);
    expect(session.showPictograms, isTrue);
    expect(session.showText, isTrue);
  });

  test('login de alumno lee rol, accesibilidad y personalización', () async {
    final api = FakeApiClient();
    final student = userJson(
      id: 's1',
      username: 'ana',
      role: 'Alumno',
      classes: ['1A'],
      accessibility: {
        'independencia': true,
        'menos_estimulos': true,
        'alumno_pictogramas': false,
        'contraste_alto': true,
      },
      personalization: {
        'confeti': true,
        'tamano_letra': true,
        'tema': 'verde',
        'recordatorio': false,
      },
    );
    api.usersById['s1'] = student;
    api.meResponse = {'id': 's1', 'username': 'ana', 'isAdmin': false};
    final session = Session(api);
    var notified = 0;
    session.addListener(() => notified++);

    await session.login('ana', 'secreta');

    expect(api.calls, [
      'login:ana:secreta',
      'me',
      'getUser:s1',
    ]);
    expect(notified, 1);
    expect(session.loggedIn, isTrue);
    expect(session.user?.id, 's1');
    expect(session.displayName, 'ana');
    expect(session.isAdmin, isFalse);
    expect(session.isTutor, isFalse);
    expect(session.isTeacher, isFalse);
    expect(session.isStaff, isFalse);
    expect(session.isCapable, isTrue);
    expect(session.lessStimuli, isTrue);
    expect(session.highContrast, isTrue);
    expect(session.showPictograms, isFalse);
    expect(session.showText, isTrue);
    expect(session.largeText, isTrue);
    expect(session.reminders, isFalse);
    expect(session.themeId, 'verde');
  });

  test('alumno sin opciones guardadas usa los valores por defecto', () async {
    final api = FakeApiClient();
    api.usersById['s1'] = userJson(id: 's1', username: 'ana');
    api.meResponse = {'id': 's1', 'username': 'ana', 'isAdmin': false};
    final session = Session(api);

    await session.login('ana', '123');

    expect(session.isCapable, isFalse);
    expect(session.lessStimuli, isFalse);
    expect(session.highContrast, isFalse);
    expect(session.showPictograms, isTrue);
    expect(session.showText, isTrue);
    expect(session.largeText, isFalse);
    expect(session.reminders, isTrue);
    expect(session.themeId, isNull);
  });

  test('alumno con alumno_pictogramas=true mantiene pictogramas', () async {
    final api = FakeApiClient();
    api.usersById['s1'] = userJson(
      id: 's1',
      username: 'ana',
      accessibility: {'alumno_pictogramas': true},
    );
    api.meResponse = {'id': 's1', 'username': 'ana', 'isAdmin': false};
    final session = Session(api);

    await session.login('ana', '123');
    expect(session.showPictograms, isTrue);
    expect(session.showText, isTrue);
  });

  test('login de profesor activa tutor, teacher y staff', () async {
    final api = FakeApiClient();
    api.usersById['t1'] = userJson(
      id: 't1',
      username: 'profe',
      role: 'Profesor',
      accessibility: {'alumno_pictogramas': false},
    );
    api.meResponse = {'id': 't1', 'username': 'profe', 'isAdmin': false};
    final session = Session(api);

    await session.login('profe', '123');

    expect(session.isTutor, isTrue);
    expect(session.isTeacher, isTrue);
    expect(session.isStaff, isTrue);
    expect(session.isAdmin, isFalse);
    expect(session.showPictograms, isTrue);
    expect(session.showText, isTrue);
  });

  test('login de familiar activa tutor y staff pero no teacher', () async {
    final api = FakeApiClient();
    api.usersById['f1'] = userJson(id: 'f1', username: 'fam', role: 'Familiar');
    api.meResponse = {'id': 'f1', 'username': 'fam', 'isAdmin': false};
    final session = Session(api);

    await session.login('fam', '123');

    expect(session.isTutor, isTrue);
    expect(session.isTeacher, isFalse);
    expect(session.isStaff, isTrue);
  });

  test('login de administradora activa admin y staff', () async {
    final api = FakeApiClient();
    api.usersById['a1'] = userJson(id: 'a1', username: 'admin', role: 'Admin');
    api.meResponse = {'id': 'a1', 'username': 'admin', 'isAdmin': true};
    final session = Session(api);

    await session.login('admin', '123');

    expect(session.isAdmin, isTrue);
    expect(session.isStaff, isTrue);
    expect(session.isTutor, isFalse);
    expect(session.isTeacher, isFalse);
  });

  test('si falla el login no queda sesión ni token', () async {
    final api = FakeApiClient();
    api.errors['login'] = ApiException('Credenciales incorrectas', statusCode: 401);
    final session = Session(api);
    var notified = 0;
    session.addListener(() => notified++);

    await expectLater(
      session.login('ana', 'mal'),
      throwsA(isA<ApiException>()),
    );
    expect(session.loggedIn, isFalse);
    expect(notified, 0);
  });

  test('si falla después de obtener token, se limpia', () async {
    final api = FakeApiClient();
    api.errors['me'] = ApiException('Sesión caducada', statusCode: 401);
    final session = Session(api);

    await expectLater(
      session.login('ana', '123'),
      throwsA(isA<ApiException>()),
    );

    expect(api.tokenPresent, isFalse);
    expect(api.calls, contains('clearToken'));
    expect(session.loggedIn, isFalse);
  });

  test('logout limpia usuario, opciones y notifica', () async {
    final api = FakeApiClient();
    api.usersById['s1'] = userJson(
      id: 's1',
      username: 'ana',
      accessibility: {
        'independencia': true,
        'menos_estimulos': true,
        'contraste_alto': true,
      },
      personalization: {
        'tamano_letra': true,
        'tema': 'coral',
        'recordatorio': false,
      },
    );
    api.meResponse = {'id': 's1', 'username': 'ana', 'isAdmin': false};
    final session = Session(api);
    await session.login('ana', '123');
    var notified = 0;
    session.addListener(() => notified++);

    await session.logout();

    expect(api.calls.last, 'logout');
    expect(notified, 1);
    expect(session.loggedIn, isFalse);
    expect(session.user, isNull);
    expect(session.isCapable, isFalse);
    expect(session.lessStimuli, isFalse);
    expect(session.highContrast, isFalse);
    expect(session.largeText, isFalse);
    expect(session.reminders, isTrue);
    expect(session.themeId, isNull);
    expect(session.showPictograms, isTrue);
    expect(session.showText, isTrue);
  });

  test('AppUser roles se derivan correctamente', () {
    const user = AppUser(
      id: 'x',
      username: 'x',
      role: UserRole.family,
    );
    expect(user.role.isTutor, isTrue);
  });
}
