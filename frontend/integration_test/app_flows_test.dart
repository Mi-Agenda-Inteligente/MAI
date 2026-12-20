import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mai/api/api_client.dart';
import 'package:mai/models/app_user.dart';
import 'package:mai/main.dart';

import '../test/helpers/fakes.dart';

Future<void> _pumpApp(WidgetTester tester, FakeApiClient api) async {
  await tester.pumpWidget(MaiApp(api: api));
  await tester.pumpAndSettle();
}

Future<void> _go(WidgetTester tester, String location) async {
  final context = tester.element(find.byType(Scaffold).first);
  GoRouter.of(context).go(location);
  await tester.pumpAndSettle();
}

String _two(int n) => n.toString().padLeft(2, '0');

String _iso(DateTime d, int hour, int minute) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)}T${_two(hour)}:${_two(minute)}:00';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('arranque: muestra el login del alumno',
      (tester) async {
    await tester.pumpWidget(MaiApp(api: _NoopApiClient()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('¡Hola! ¿Quién eres?'), findsOneWidget);
    expect(find.text('Con mi usuario'), findsOneWidget);
    expect(find.text('Con pictogramas'), findsOneWidget);
  });

  testWidgets(
      'alumno: login por usuario, bienvenida, inicio, pestañas y salir',
      (tester) async {
    final api = FakeApiClient();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    api.meResponse = {'id': 's1', 'username': 'ana', 'isAdmin': false};
    api.usersById['s1'] = userJson(
      id: 's1',
      username: 'ana',
      role: 'Alumno',
      accessibility: {
        'independencia': false,
        'menos_estimulos': true,
        'alumno_pictogramas': false,
        'contraste_alto': false,
      },
      personalization: {'recordatorio': true},
    );
    api.activitiesByStudent['s1'] = [
      activityJson(
        id: 1,
        descripcion: 'Desayunar\nLeche y tostadas',
        fechaInicio: _iso(tomorrow, 9, 0),
        fechaFin: _iso(tomorrow, 9, 30),
      ),
      activityJson(
        id: 2,
        descripcion: 'Tarea completada',
        completa: true,
        fechaInicio: _iso(tomorrow, 10, 0),
        fechaFin: _iso(tomorrow, 10, 30),
      ),
    ];

    await _pumpApp(tester, api);
    expect(find.text('¡Hola! ¿Quién eres?'), findsOneWidget);

    // Login del alumno con usuario y contraseña.
    await tester.tap(find.text('Con mi usuario'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe tu usuario'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'ana');
    await tester.enterText(find.byType(TextField).at(1), 'pass');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    // El router lleva a la bienvenida del alumno.
    expect(find.text('Bienvenido a tu agenda'), findsOneWidget);
    await tester.tap(find.text('Continuar a tus tareas'));
    await tester.pumpAndSettle();

    // Inicio con la próxima actividad pendiente (no la completada).
    expect(find.text('Estas son tus próximas actividades:'), findsOneWidget);
    expect(find.text('Desayunar'), findsOneWidget);
    expect(find.text('Tarea completada'), findsNothing);

    // Pestaña Hoy.
    await tester.tap(find.text('Hoy'));
    await tester.pumpAndSettle();
    expect(find.text('HOY'), findsOneWidget);

    // Pestaña Semana.
    await tester.tap(find.text('Semana'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Día anterior'), findsOneWidget);
    expect(find.byTooltip('Día siguiente'), findsOneWidget);

    // Pestaña Completadas.
    await tester.tap(find.text('Completadas'));
    await tester.pumpAndSettle();
    expect(find.text('Tareas completadas'), findsOneWidget);
    expect(find.text('Tarea completada'), findsOneWidget);

    // Cerrar sesión vuelve al login público.
    await tester.tap(find.text('Salir'));
    await tester.pumpAndSettle();
    expect(find.text('¡Hola! ¿Quién eres?'), findsOneWidget);
  });

  testWidgets('alumno: error de red en inicio y sesión caducada',
      (tester) async {
    final api = FakeApiClient();
    api.meResponse = {'id': 's1', 'username': 'ana', 'isAdmin': false};
    api.usersById['s1'] = userJson(
      id: 's1',
      username: 'ana',
      role: 'Alumno',
      accessibility: {'alumno_pictogramas': false},
    );
    api.errors['getActivities'] =
        ApiException('Sesión caducada', statusCode: 401);

    await _pumpApp(tester, api);
    await tester.tap(find.text('Con mi usuario'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'ana');
    await tester.enterText(find.byType(TextField).at(1), 'pass');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar a tus tareas'));
    await tester.pumpAndSettle();

    // Un 401 limpia la sesión y el router devuelve al login.
    expect(find.text('¡Hola! ¿Quién eres?'), findsOneWidget);
  });

  testWidgets('personal: login, error de credenciales y listado de usuarios',
      (tester) async {
    final api = FakeApiClient();
    final admin = userJson(
      id: 'a1',
      username: 'admin',
      role: 'Admin',
    );
    final student = userJson(
      id: 's1',
      username: 'ana',
      role: 'Alumno',
      classes: ['1A'],
    );
    api.meResponse = {'id': 'a1', 'username': 'admin', 'isAdmin': true};
    api.users = [admin, student];
    api.usersById['a1'] = admin;
    api.usersById['s1'] = student;

    await _pumpApp(tester, api);
    await _go(tester, '/login/staff');
    expect(find.text('¡Bienvenido!\nInicia sesión:'), findsOneWidget);

    // Error de credenciales mostrado en pantalla.
    api.errors['login'] =
        ApiException('Usuario o contraseña incorrectos.', statusCode: 401);
    await tester.enterText(find.byType(TextFormField).at(0), 'admin');
    await tester.enterText(find.byType(TextFormField).at(1), 'mal');
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Usuario o contraseña incorrectos.'), findsOneWidget);

    // Reintento correcto: la administradora entra en su listado.
    api.errors.remove('login');
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Usuarios'), findsOneWidget);
    expect(find.text('Usuario: admin'), findsOneWidget);
    expect(find.text('Usuario: ana'), findsOneWidget);
    expect(find.text('Clases: 1A'), findsOneWidget);

    // Alta de un profesor desde el listado.
    await tester.tap(find.text('Nuevo usuario'));
    await tester.pumpAndSettle();
    expect(find.text('Nuevo usuario'), findsWidgets);
    await tester.tap(find.byType(DropdownButtonFormField<UserRole>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profesor').last);
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'profe2');
    await tester.enterText(fields.at(1), 'clave123');
    await tester.tap(find.text('Crear usuario'));
    await tester.pumpAndSettle();

    expect(api.createdUsers.single['username'], 'profe2');
    expect(find.text('Usuario: profe2'), findsOneWidget);
  });

  testWidgets('profesor: login del personal y tutoría con alumnos y clases',
      (tester) async {
    final api = FakeApiClient();
    final teacher = userJson(id: 't1', username: 'profe', role: 'Profesor');
    api.meResponse = {'id': 't1', 'username': 'profe', 'isAdmin': false};
    api.usersById['t1'] = teacher;
    api.users = [teacher];
    api.students = [
      userJson(id: 's1', username: 'ana', role: 'Alumno', classes: ['1A']),
    ];
    api.classes = [
      {'id': 1, 'nombre': '1A'},
    ];
    api.classStudents[1] = [
      {'id': 's1', 'username': 'ana'},
    ];

    await _pumpApp(tester, api);
    await _go(tester, '/login/staff');
    await tester.enterText(find.byType(TextFormField).at(0), 'profe');
    await tester.enterText(find.byType(TextFormField).at(1), 'pass');
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();

    expect(find.text('Hola, profe'), findsOneWidget);
    expect(find.text('Alumno: ana'), findsOneWidget);
    expect(find.text('Clase: 1A'), findsOneWidget);

    // Salir cierra la sesión y vuelve al login del alumno.
    await tester.tap(find.text('Salir'));
    await tester.pumpAndSettle();
    expect(find.text('¡Hola! ¿Quién eres?'), findsOneWidget);
  });
}

/// Cliente que no debe usarse: el test de arranque solo comprueba la UI inicial.
class _NoopApiClient extends ApiClient {
  @override
  Future<Map<String, dynamic>> login(String username, String password) async =>
      throw StateError('No se esperaba login');
}
