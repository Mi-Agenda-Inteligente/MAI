import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mai/api/api_client.dart';

class _RecordedRequest {
  final String method;
  final Uri url;
  final Map<String, String> headers;
  final String body;

  _RecordedRequest(http.Request request)
      : method = request.method,
        url = request.url,
        headers = {for (final e in request.headers.entries) e.key.toLowerCase(): e.value},
        body = request.body;

  Map<String, dynamic> get jsonBody =>
      jsonDecode(body) as Map<String, dynamic>;

  dynamic get anyBody => jsonDecode(body);
}

class _Harness {
  final List<_RecordedRequest> requests = [];
  late final ApiClient api;

  _Harness(Future<http.Response> Function(http.Request request) handler) {
    api = ApiClient(
      client: MockClient((request) async {
        requests.add(_RecordedRequest(request));
        return handler(request);
      }),
    );
  }

  _RecordedRequest get last => requests.last;
}

http.Response _json(Object? body, {int status = 200}) =>
    http.Response(jsonEncode(body), status);

void main() {
  group('Formato de fechas y horas', () {
    test('formatApiDateTime compone ISO local con ceros', () {
      expect(
        ApiClient.formatApiDateTime(DateTime(2026, 3, 4), 8, 5),
        '2026-03-04T08:05:00',
      );
      expect(
        ApiClient.formatApiDateTime(DateTime(2026, 12, 31), 23, 59),
        '2026-12-31T23:59:00',
      );
    });

    test('formatDate usa DD/MM/AA', () {
      expect(ApiClient.formatDate(DateTime(2026, 1, 2)), '02/01/26');
      expect(ApiClient.formatDate(DateTime(2005, 11, 30)), '30/11/05');
    });

    test('formatTime usa HH:MM', () {
      expect(ApiClient.formatTime(7, 4), '07:04');
      expect(ApiClient.formatTime(19, 45), '19:45');
    });
  });

  group('Autenticación HTTP', () {
    test('login guarda el token y lo envía como Bearer en siguientes peticiones', () async {
      final h = _Harness((request) async {
        if (request.url.path == '/auth/login') {
          return _json({'token': 'abc123'});
        }
        if (request.url.path == '/auth/me') {
          return _json({'id': 'u1', 'username': 'ana', 'isAdmin': false});
        }
        return _json({}, status: 404);
      });

      expect(h.api.hasToken, isFalse);
      final login = await h.api.login('ana', 'secreta');

      expect(login['token'], 'abc123');
      expect(h.api.hasToken, isTrue);
      expect(h.requests[0].method, 'POST');
      expect(h.requests[0].url.toString(), 'http://localhost:3000/auth/login');
      expect(h.requests[0].headers['content-type'], 'application/json');
      expect(h.requests[0].headers.containsKey('authorization'), isFalse);
      expect(h.requests[0].jsonBody, {
        'username': 'ana',
        'password': 'secreta',
      });

      final me = await h.api.me();
      expect(me['username'], 'ana');
      expect(h.last.method, 'GET');
      expect(h.last.url.path, '/auth/me');
      expect(h.last.headers['authorization'], 'Bearer abc123');
    });

    test('login 401 lanza mensaje de credenciales y no guarda token', () async {
      final h = _Harness((_) async => http.Response('no', 401));

      await expectLater(
        h.api.login('ana', 'mal'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having(
                (e) => e.message,
                'message',
                'Revisa tu usuario y tu contraseña e inténtalo otra vez.',
              ),
        ),
      );
      expect(h.api.hasToken, isFalse);
    });

    test('login con error inesperado usa mensaje genérico', () async {
      final h = _Harness((_) async => http.Response('fallo', 500));

      await expectLater(
        h.api.login('ana', 'secreta'),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 500),
        ),
      );
    });

    test('logout limpia el token aunque la API falle', () async {
      final h = _Harness((request) async {
        if (request.url.path == '/auth/login') {
          return _json({'token': 'token'});
        }
        return http.Response('error', 500);
      });
      await h.api.login('ana', 'secreta');

      await h.api.logout();

      expect(h.api.hasToken, isFalse);
      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/auth/logout');
      expect(h.last.headers['authorization'], 'Bearer token');
    });

    test('clearToken borra el token sin petición', () async {
      final h = _Harness((_) async => _json({'token': 't'}));
      await h.api.login('ana', 'secreta');
      final count = h.requests.length;

      h.api.clearToken();

      expect(h.api.hasToken, isFalse);
      expect(h.requests.length, count);
    });

    test('un fallo de red se traduce a ApiException amable', () async {
      final h = _Harness((_) async => throw Exception('sin conexión'));

      await expectLater(
        h.api.me(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'No he podido conectar. Comprueba tu conexión a internet.',
          ),
        ),
      );
    });
  });

  group('Usuarios', () {
    test('getUsers sin filtros y con filtros construye la URL', () async {
      final h = _Harness((_) async => _json([
        {'id': 'u1', 'username': 'ana', 'role': 'Alumno', 'classes': []},
      ]));

      final all = await h.api.getUsers();
      expect(all.single['username'], 'ana');
      expect(h.last.url.toString(), 'http://localhost:3000/users');

      await h.api.getUsers(username: 'ana', role: 'Alumno');
      expect(h.last.url.path, '/users');
      expect(h.last.url.queryParameters, {
        'username': 'ana',
        'role': 'Alumno',
      });

      await h.api.getUsers(username: '', role: null);
      expect(h.last.url.hasQuery, isFalse);
    });

    test('getUser consulta /users/{id}', () async {
      final h = _Harness((_) async => _json({'id': 'u1', 'username': 'ana'}));

      final data = await h.api.getUser('u1');

      expect(data['username'], 'ana');
      expect(h.last.method, 'GET');
      expect(h.last.url.path, '/users/u1');
    });

    test('createUser envía datos, foto y opciones repartidas', () async {
      final h = _Harness((_) async => http.Response('', 201));

      await h.api.createUser(
        username: 'ana',
        password: '1234',
        role: 'Alumno',
        foto: 'base64',
        accessibilityOptions: {
          'independencia': true,
          'confeti': false,
          'tema': 'verde',
        },
      );

      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/users');
      expect(h.last.jsonBody, {
        'username': 'ana',
        'password': '1234',
        'role': 'Alumno',
        'foto': 'base64',
        'opciones_accesibilidad': {'independencia': true},
        'opciones_personalizacion': {'confeti': false, 'tema': 'verde'},
      });
    });

    test('createUser omite campos opcionales nulos o vacíos', () async {
      final h = _Harness((_) async => http.Response('', 201));

      await h.api.createUser(
        username: 'ana',
        password: '1234',
        role: 'Profesor',
        accessibilityOptions: {},
      );

      expect(h.last.jsonBody, {
        'username': 'ana',
        'password': '1234',
        'role': 'Profesor',
      });
    });

    test('createUser traduce 409 y 400', () async {
      final conflict = _Harness((_) async => http.Response('', 409));
      await expectLater(
        conflict.api.createUser(username: 'a', password: 'b', role: 'Alumno'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having(
                (e) => e.message,
                'message',
                'Ya existe un usuario con ese nombre.',
              ),
        ),
      );

      final bad = _Harness((_) async => http.Response('', 400));
      await expectLater(
        bad.api.createUser(username: '', password: '', role: 'Alumno'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having(
                (e) => e.message,
                'message',
                'El nombre o la contraseña no son válidos. Revísalos.',
              ),
        ),
      );
    });

    test('changeRole envía el rol y traduce 409', () async {
      final h = _Harness((_) async => http.Response('', 204));
      await h.api.changeRole('u1', 'Profesor');
      expect(h.last.url.path, '/users/u1/role');
      expect(h.last.method, 'POST');
      expect(h.last.jsonBody, {'role': 'Profesor'});

      final conflict = _Harness((_) async => http.Response('', 409));
      await expectLater(
        conflict.api.changeRole('u1', 'Alumno'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having(
                (e) => e.message,
                'message',
                'No se puede cambiar el rol del último administrador.',
              ),
        ),
      );
    });

    test('updateUser envía solo lo presente y reparte opciones', () async {
      final h = _Harness((_) async => http.Response('', 204));

      await h.api.updateUser('u1');
      expect(h.last.jsonBody, isEmpty);

      await h.api.updateUser(
        'u1',
        username: 'nuevo',
        foto: 'foto',
        accessibilityOptions: {'confeti': true, 'menos_estimulos': false},
      );
      expect(h.last.url.path, '/users/u1');
      expect(h.last.jsonBody, {
        'username': 'nuevo',
        'foto': 'foto',
        'opciones_accesibilidad': {'menos_estimulos': false},
        'opciones_personalizacion': {'confeti': true},
      });
    });

    test('deleteUser traduce 409 y 404', () async {
      final h = _Harness((_) async => http.Response('', 204));
      await h.api.deleteUser('u1');
      expect(h.last.method, 'DELETE');
      expect(h.last.url.path, '/users/u1');

      for (final entry in {
        409: 'No se puede eliminar al último administrador.',
        404: 'Ese usuario ya no existe.',
      }.entries) {
        final fail = _Harness((_) async => http.Response('', entry.key));
        await expectLater(
          fail.api.deleteUser('u1'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', entry.key)
                .having((e) => e.message, 'message', entry.value),
          ),
        );
      }
    });

    test('changePassword envía nueva y actual opcional, y traduce 400', () async {
      final h = _Harness((_) async => http.Response('', 204));

      await h.api.changePassword('u1', newPassword: 'nueva');
      expect(h.last.url.path, '/users/u1/password');
      expect(h.last.jsonBody, {'new_password': 'nueva'});

      await h.api.changePassword(
        'u1',
        newPassword: 'nueva',
        currentPassword: 'vieja',
      );
      expect(h.last.jsonBody, {
        'new_password': 'nueva',
        'current_password': 'vieja',
      });

      final bad = _Harness((_) async => http.Response('', 400));
      await expectLater(
        bad.api.changePassword('u1', newPassword: 'x'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having(
                (e) => e.message,
                'message',
                'No se ha podido cambiar la contraseña. Revisa la contraseña actual.',
              ),
        ),
      );
    });
  });

  group('Clases', () {
    test('getClasses, getClassStudents y getClassProfessors', () async {
      final h = _Harness((request) async {
        if (request.url.path == '/class') {
          return _json([
            {'id': 1, 'nombre': '1A'},
          ]);
        }
        if (request.url.path.endsWith('/alum')) {
          return _json([
            {'id': 's1', 'username': 'ana'},
          ]);
        }
        return _json([
          {'id': 't1', 'username': 'profe'},
        ]);
      });

      final classes = await h.api.getClasses();
      expect(classes.single['nombre'], '1A');
      expect(h.last.url.path, '/class');

      final students = await h.api.getClassStudents(1);
      expect(students.single['id'], 's1');
      expect(h.last.url.path, '/class/1/alum');

      final professors = await h.api.getClassProfessors(1);
      expect(professors.single['id'], 't1');
      expect(h.last.url.path, '/class/1/prof');
    });

    test('createClass traduce 409 y 400', () async {
      final h = _Harness((_) async => http.Response('', 201));
      await h.api.createClass('3C');
      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/class');
      expect(h.last.jsonBody, {'nombre': '3C'});

      final conflict = _Harness((_) async => http.Response('', 409));
      await expectLater(
        conflict.api.createClass('1A'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Ya existe una clase con ese nombre.',
          ),
        ),
      );

      final bad = _Harness((_) async => http.Response('', 400));
      await expectLater(
        bad.api.createClass(''),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'El nombre de la clase no es válido. Revísalo.',
          ),
        ),
      );
    });

    test('add/removeUserFromClass usan métodos y rutas correctas', () async {
      final h = _Harness((_) async => http.Response('', 204));

      await h.api.addUserToClass('u1', 4);
      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/users/u1/classes/4');

      await h.api.removeUserFromClass('u1', 4);
      expect(h.last.method, 'DELETE');
      expect(h.last.url.path, '/users/u1/classes/4');
    });

    test('add/removeUserFromClass traducen 422', () async {
      final h = _Harness((_) async => http.Response('', 422));

      await expectLater(
        h.api.addUserToClass('u1', 4),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 422)
              .having(
                (e) => e.message,
                'message',
                'Ese usuario no se puede añadir a esa clase.',
              ),
        ),
      );
      await expectLater(
        h.api.removeUserFromClass('u1', 4),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 422)),
      );
    });
  });

  group('Alumnos', () {
    test('getStudents consulta /alum', () async {
      final h = _Harness((_) async => _json([
        {'id': 's1', 'username': 'ana', 'role': 'Alumno'},
      ]));

      final students = await h.api.getStudents();

      expect(h.last.url.path, '/alum');
      expect(students.single['username'], 'ana');
    });

    test('assignStudent envía ids y traduce 404', () async {
      final h = _Harness((_) async => http.Response('', 204));
      await h.api.assignStudent(studentId: 's1', tutorId: 't1');
      expect(h.last.url.path, '/alum');
      expect(h.last.jsonBody, {'student_id': 's1', 'tutor_id': 't1'});

      final missing = _Harness((_) async => http.Response('', 404));
      await expectLater(
        missing.api.assignStudent(studentId: 's1', tutorId: 't1'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having(
                (e) => e.message,
                'message',
                'No se ha encontrado al alumno o al tutor.',
              ),
        ),
      );
    });
  });

  group('Actividades', () {
    test('getActivities y getActivity', () async {
      final h = _Harness((request) async {
        if (request.url.path == '/alum/s1/act') {
          return _json([
            {'id': 1, 'descripcion': 'Tarea'},
          ]);
        }
        return _json({'id': 1, 'descripcion': 'Tarea'});
      });

      final list = await h.api.getActivities('s1');
      expect(list.single['id'], 1);
      expect(h.last.url.path, '/alum/s1/act');

      final one = await h.api.getActivity('s1', 1);
      expect(one['id'], 1);
      expect(h.last.url.path, '/alum/s1/act/1');
    });

    test('createActivity envía todos los campos y normaliza el tipo', () async {
      final h = _Harness(
        (_) async => _json(
          {'id': 7, 'descripcion': 'Tarea\nDesc', 'pictogramas': [1]},
          status: 201,
        ),
      );

      final created = await h.api.createActivity(
        's1',
        pictogramas: [1, 2],
        start: '2026-11-04T08:00:00',
        end: '2026-11-04T09:00:00',
        description: 'Descripción',
        tipo: '  ComEdor ',
        planId: 5,
        includePlanB: true,
      );

      expect(created['id'], 7);
      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/alum/s1/act');
      expect(h.last.jsonBody, {
        'pictogramas': [1, 2],
        'fecha_inicio': '2026-11-04T08:00:00',
        'fecha_fin': '2026-11-04T09:00:00',
        'descripcion': 'Descripción',
        'tipo': 'comedor',
        'planb_id': 5,
      });
    });

    test('createActivity omite descripción vacía, tipo vacío y plan si no aplica', () async {
      final h = _Harness((_) async => _json({'id': 8}, status: 201));

      await h.api.createActivity(
        's1',
        pictogramas: [],
        start: 'inicio',
        end: 'fin',
        description: '',
        tipo: '   ',
        planId: 4,
      );

      expect(h.last.jsonBody, {
        'pictogramas': [],
        'fecha_inicio': 'inicio',
        'fecha_fin': 'fin',
      });
    });

    test('createActivity con includePlanB y planId null envía planb_id null', () async {
      final h = _Harness((_) async => _json({'id': 9}, status: 201));

      await h.api.createActivity(
        's1',
        pictogramas: [1],
        start: 'a',
        end: 'b',
        planId: null,
        includePlanB: true,
      );

      expect(h.last.jsonBody.containsKey('planb_id'), isTrue);
      expect(h.last.jsonBody['planb_id'], isNull);
    });

    test('updateActivity usa /act/{id} con el mismo cuerpo común', () async {
      final h = _Harness((_) async => _json({'id': 3, 'descripcion': 'Nueva'}));

      final updated = await h.api.updateActivity(
        's1',
        3,
        pictogramas: [4],
        start: 'a',
        end: 'b',
        description: 'Nueva',
      );

      expect(updated['descripcion'], 'Nueva');
      expect(h.last.url.path, '/alum/s1/act/3');
      expect(h.last.jsonBody, {
        'pictogramas': [4],
        'fecha_inicio': 'a',
        'fecha_fin': 'b',
        'descripcion': 'Nueva',
      });
    });

    test('setActivityCompletion envía completa y deleteActivity usa DELETE', () async {
      final h = _Harness((request) async {
        if (request.method == 'DELETE') return http.Response('', 204);
        return _json({'id': 3, 'completa': true});
      });

      final completed = await h.api.setActivityCompletion('s1', 3, done: true);
      expect(completed['completa'], isTrue);
      expect(h.last.url.path, '/alum/s1/act/3/completa');
      expect(h.last.jsonBody, {'completa': true});

      await h.api.deleteActivity('s1', 3);
      expect(h.last.method, 'DELETE');
      expect(h.last.url.path, '/alum/s1/act/3');
    });

    test('actividades de clase: listar, crear, actualizar y eliminar', () async {
      final h = _Harness((request) async {
        if (request.method == 'GET') {
          return _json([
            {'id': 1, 'descripcion': 'Clase'},
          ]);
        }
        if (request.method == 'DELETE') return http.Response('', 204);
        return _json({'id': 2, 'descripcion': 'Creada'}, status: 201);
      });

      final list = await h.api.getClassActivities(5);
      expect(list.single['id'], 1);
      expect(h.last.url.path, '/class/5/act');

      final created = await h.api.createClassActivity(
        5,
        pictogramas: [1],
        start: 'a',
        end: 'b',
        description: 'Creada',
      );
      expect(created['id'], 2);
      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/class/5/act');
      expect(h.last.jsonBody['descripcion'], 'Creada');

      final updated = await h.api.updateClassActivity(
        5,
        2,
        pictogramas: [],
        start: 'c',
        end: 'd',
      );
      expect(updated['id'], 2);
      expect(h.last.url.path, '/class/5/act/2');

      await h.api.deleteClassActivity(5, 2);
      expect(h.last.method, 'DELETE');
      expect(h.last.url.path, '/class/5/act/2');
    });
  });

  group('Planes B', () {
    test('listar y obtener plan B', () async {
      final h = _Harness((request) async {
        if (request.url.path == '/act/planb') {
          return _json([
            {'id': 1, 'nombre': 'Plan'},
          ]);
        }
        return _json({'id': 1, 'nombre': 'Plan'});
      });

      final list = await h.api.getPlansB();
      expect(list.single['nombre'], 'Plan');
      expect(h.last.url.path, '/act/planb');

      final one = await h.api.getPlanB(1);
      expect(one['id'], 1);
      expect(h.last.url.path, '/act/planb/1');
    });

    test('createPlanB y updatePlanB envían campos recortados', () async {
      final h = _Harness(
        (_) async => _json({'id': 1, 'nombre': 'Plan'}, status: 201),
      );

      await h.api.createPlanB(
        nombre: '  Plan  ',
        descripcion: '  Desc  ',
        pictogramas: [1, 2],
      );
      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/act/planb');
      expect(h.last.jsonBody, {
        'nombre': 'Plan',
        'descripcion': 'Desc',
        'pictogramas': [1, 2],
      });

      await h.api.updatePlanB(
        1,
        nombre: 'Otro',
        descripcion: '',
        pictogramas: [],
      );
      expect(h.last.url.path, '/act/planb/1');
      expect(h.last.jsonBody, {
        'nombre': 'Otro',
        'descripcion': '',
        'pictogramas': [],
      });
    });

    test('createPlanB traduce 400 con mensaje de nombre vacío', () async {
      final h = _Harness((_) async => http.Response('', 400));

      await expectLater(
        h.api.createPlanB(nombre: '', descripcion: '', pictogramas: []),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having(
                (e) => e.message,
                'message',
                'El nombre del plan B no puede estar vacío.',
              ),
        ),
      );
    });

    test('deletePlanB usa DELETE', () async {
      final h = _Harness((_) async => http.Response('', 204));

      await h.api.deletePlanB(3);

      expect(h.last.method, 'DELETE');
      expect(h.last.url.path, '/act/planb/3');
    });
  });

  group('Comedor y tipos de menú', () {
    test('getComedorMenus y assignComedorMenu', () async {
      final h = _Harness((request) async {
        if (request.method == 'GET') {
          return _json([
            {'id_alum': 's1', 'id_menu': 'basica', 'alias': 'ana'},
          ]);
        }
        return http.Response('', 204);
      });

      final menus = await h.api.getComedorMenus();
      expect(menus.single['id_menu'], 'basica');
      expect(h.last.url.toString(), 'http://localhost:3000/act/comedor');

      await h.api.getComedorMenus(classId: 7);
      expect(h.last.url.queryParameters, {'clase': '7'});

      await h.api.assignComedorMenu('alumno con espacio', ' sin gluten ');
      expect(h.last.method, 'POST');
      expect(h.last.url.toString(), endsWith('/act/comedor/alumno%20con%20espacio'));
      expect(h.last.jsonBody, {'id_menu': 'sin gluten'});
    });

    test('getMenuTypes devuelve solo ids no vacíos y recortados', () async {
      final h = _Harness((_) async => _json([
        {'id': ' basica '},
        {'id': ''},
        {'id': null},
        {'id': 'triturada'},
      ]));

      final types = await h.api.getMenuTypes();

      expect(h.last.url.path, '/act/menu/types');
      expect(types, ['basica', 'triturada']);
    });

    test('createMenuType, renameMenuType y deleteMenuType', () async {
      final h = _Harness((request) async {
        if (request.method == 'DELETE') return http.Response('', 204);
        return http.Response('', 201);
      });

      await h.api.createMenuType('  basica ');
      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/act/menu/types');
      expect(h.last.jsonBody, {'id': 'basica'});

      await h.api.renameMenuType('sin gluten', '  celiaca ');
      expect(h.last.url.toString(), endsWith('/act/menu/types/sin%20gluten'));
      expect(h.last.jsonBody, {'id': 'celiaca'});

      await h.api.deleteMenuType('con espacio');
      expect(h.last.method, 'DELETE');
      expect(h.last.url.toString(), endsWith('/act/menu/types/con%20espacio'));
    });

    test('errores de tipos de menú se traducen a mensajes amables', () async {
      final c400 = _Harness((_) async => http.Response('', 400));
      await expectLater(
        c400.api.createMenuType(''),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'El nombre del tipo de menú no puede estar vacío.',
          ),
        ),
      );

      final c409 = _Harness((_) async => http.Response('', 409));
      await expectLater(
        c409.api.createMenuType('basica'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Ya existe un tipo de menú con ese nombre.',
          ),
        ),
      );
      await expectLater(
        c409.api.renameMenuType('a', 'b'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 409)),
      );
      await expectLater(
        c409.api.deleteMenuType('basica'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'No se puede eliminar porque hay alumnos con este tipo de menú asignado.',
          ),
        ),
      );
    });
  });

  group('Reparto de menús', () {
    test('getDeliveredMenus consulta y filtra por clase', () async {
      final h = _Harness((_) async => _json([
        {'id_alum': 's1', 'alias': 'ana', 'entregado': true},
      ]));

      final menus = await h.api.getDeliveredMenus();
      expect(menus.single['entregado'], isTrue);
      expect(h.last.url.toString(), 'http://localhost:3000/act/menu');

      await h.api.getDeliveredMenus(classId: 3);
      expect(h.last.url.queryParameters, {'clase': '3'});
    });

    test('setDeliveredMenu envía entregado y codifica el id', () async {
      final h = _Harness((_) async => http.Response('', 204));

      await h.api.setDeliveredMenu('alumno 1', true);

      expect(h.last.method, 'POST');
      expect(h.last.url.toString(), endsWith('/act/menu/alumno%201'));
      expect(h.last.jsonBody, {'entregado': true});
    });
  });

  group('Manejo común de errores HTTP', () {
    Future<ApiException> captureError(int status) async {
      final h = _Harness((_) async => http.Response('error', status));
      try {
        await h.api.getUser('u1');
        fail('Debió lanzar ApiException');
      } on ApiException catch (e) {
        return e;
      }
    }

    test('401 lanza mensaje de sesión caducada', () async {
      final e = await captureError(401);
      expect(e.statusCode, 401);
      expect(e.isUnauthorized, isTrue);
      expect(e.message, 'Tu sesión ha caducado. Vuelve a entrar.');
    });

    test('403 lanza mensaje sin permiso', () async {
      final e = await captureError(403);
      expect(e.statusCode, 403);
      expect(e.message, 'No tienes permiso para hacer esto.');
    });

    test('404 lanza mensaje de no encontrado', () async {
      final e = await captureError(404);
      expect(e.statusCode, 404);
      expect(e.message, 'No se ha encontrado lo que buscas.');
    });

    test('otros códigos lanzan mensaje genérico', () async {
      final e = await captureError(500);
      expect(e.statusCode, 500);
      expect(e.isUnauthorized, isFalse);
      expect(
        e.message,
        'Algo no ha ido bien. Inténtalo de nuevo en un momento.',
      );
    });

    test('ApiException.toString devuelve su mensaje', () {
      expect(ApiException('hola').toString(), 'hola');
    });
  });
}
