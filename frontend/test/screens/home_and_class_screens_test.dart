import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mai/api/api_client.dart';
import 'package:mai/screens/activities_screen.dart';
import 'package:mai/screens/agenda_screen.dart';
import 'package:mai/screens/class_screen.dart';
import 'package:mai/screens/student_home_screen.dart';
import 'package:mai/screens/tutor_home_screen.dart';
import 'package:mai/state/session.dart';

import '../helpers/fakes.dart';

Future<void> _mountRouter(
  WidgetTester tester,
  GoRouter router, {
  required Session session,
}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await pumpRouterWithProviders(tester, router, session: session);
}

String _two(int n) => n.toString().padLeft(2, '0');

String _iso(DateTime d, int hour, int minute) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)}T${_two(hour)}:${_two(minute)}:00';

Future<Session> _student(FakeApiClient api, {Map<String, dynamic>? accessibility}) =>
    loggedSession(
      api,
      user: userJson(
        id: 's1',
        username: 'ana',
        role: 'Alumno',
        accessibility: accessibility ?? {'alumno_pictogramas': false},
      ),
    );

Future<Session> _teacher(FakeApiClient api) => loggedSession(
      api,
      user: userJson(id: 't1', username: 'profe', role: 'Profesor'),
    );

Future<Session> _admin(FakeApiClient api) => loggedSession(
      api,
      user: userJson(id: 'a1', username: 'admin', role: 'Admin'),
    );

void main() {
  group('StudentHomeScreen', () {
    GoRouter routerFor() => GoRouter(
          initialLocation: '/home',
          routes: [
            GoRoute(path: '/home', builder: (_, _) => const StudentHomeScreen()),
            GoRoute(
              path: '/agenda',
              builder: (_, _) => const Scaffold(body: Text('agenda')),
            ),
            GoRoute(
              path: '/activities/planb/:id',
              builder: (_, _) => const Scaffold(body: Text('plan b')),
            ),
          ],
        );

    testWidgets('muestra las próximas actividades y abre añadir',
        (tester) async {
      final api = FakeApiClient();
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      api.activitiesByStudent['s1'] = [
        activityJson(
          id: 1,
          descripcion: 'Desayunar\nLeche y tostadas',
          fechaInicio: _iso(tomorrow, 9, 0),
          fechaFin: _iso(tomorrow, 9, 30),
        ),
        activityJson(
          id: 2,
          descripcion: 'Ya hecha',
          completa: true,
          fechaInicio: _iso(tomorrow, 10, 0),
          fechaFin: _iso(tomorrow, 11, 0),
        ),
        activityJson(
          id: 3,
          descripcion: 'Pasada',
          fechaInicio: '2020-01-01T09:00:00',
          fechaFin: '2020-01-01T10:00:00',
        ),
      ];
      final session = await _student(
        api,
        accessibility: {'independencia': true, 'alumno_pictogramas': false},
      );
      await _mountRouter(tester, routerFor(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('Estas son tus próximas actividades:'), findsOneWidget);
      expect(find.text('Desayunar'), findsOneWidget);
      expect(find.text('Ya hecha'), findsNothing);
      expect(find.text('Pasada'), findsNothing);
      expect(find.text('Añadir actividad'), findsOneWidget);

      await tester.tap(find.text('Añadir actividad'));
      await tester.pumpAndSettle();
      expect(find.text('agenda'), findsOneWidget);
    });

    testWidgets('muestra estado vacío', (tester) async {
      final api = FakeApiClient();
      final session = await _student(api);
      await _mountRouter(tester, routerFor(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('No tienes actividades próximas.'), findsOneWidget);
      expect(find.text('Añadir actividad'), findsNothing);
    });

    testWidgets('muestra error y reintenta', (tester) async {
      final api = FakeApiClient()
        ..errors['getActivities'] =
            ApiException('Sin acceso a actividades', statusCode: 500);
      final session = await _student(api);
      await _mountRouter(tester, routerFor(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('Sin acceso a actividades'), findsOneWidget);

      api.errors.remove('getActivities');
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      api.activitiesByStudent['s1'] = [
        activityJson(
          id: 5,
          descripcion: 'Dormir',
          fechaInicio: _iso(tomorrow, 21, 0),
          fechaFin: _iso(tomorrow, 22, 0),
        ),
      ];
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Dormir'), findsOneWidget);
    });
  });

  group('TutorHomeScreen', () {
    GoRouter routerFor() => GoRouter(
          initialLocation: '/tutor',
          routes: [
            GoRoute(path: '/tutor', builder: (_, _) => const TutorHomeScreen()),
            GoRoute(
              path: '/tutor/users/new',
              builder: (_, _) => const Scaffold(body: Text('nuevo alumno')),
            ),
            GoRoute(
              path: '/tutor/planb',
              builder: (_, _) => const Scaffold(body: Text('planes')),
            ),
            GoRoute(
              path: '/tutor/planb/form',
              builder: (_, _) => const Scaffold(body: Text('form plan')),
            ),
            GoRoute(
              path: '/tutor/classes/detail',
              builder: (_, _) => const Scaffold(body: Text('clase')),
            ),
          ],
        );

    testWidgets('profesor ve alumnos, planes y clases', (tester) async {
      final api = FakeApiClient()
        ..students = [
          userJson(id: 's1', username: 'ana', role: 'Alumno', classes: ['1A']),
        ]
        ..classes = [
          {'id': 1, 'nombre': '1A'},
        ]
        ..classStudents[1] = [
          {'id': 's1', 'username': 'ana'},
        ];
      final session = await _teacher(api);
      await _mountRouter(tester, routerFor(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('Hola, profe'), findsOneWidget);
      expect(find.text('Alumno: ana'), findsOneWidget);
      expect(find.text('Clase: 1A'), findsOneWidget);
      expect(find.text('Añadir alumno'), findsOneWidget);

      await tester.tap(find.text('Añadir alumno'));
      await tester.pumpAndSettle();
      expect(find.text('nuevo alumno'), findsOneWidget);
    });

    testWidgets('muestra error de carga y reintenta', (tester) async {
      final api = FakeApiClient()
        ..errors['getStudents'] =
            ApiException('Fallo al cargar alumnos', statusCode: 500);
      final session = await _teacher(api);
      await _mountRouter(tester, routerFor(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('Fallo al cargar alumnos'), findsOneWidget);
      api.errors.remove('getStudents');
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Todavía no tienes alumnos asignados.'), findsOneWidget);
    });
  });

  group('ClassesScreen', () {
    testWidgets('lista clases, alumnos sin clase y crea una nueva',
        (tester) async {
      final api = FakeApiClient()
        ..users = [
          userJson(id: 'a1', username: 'admin', role: 'Admin'),
          userJson(id: 's1', username: 'ana', role: 'Alumno', classes: ['1A']),
          userJson(id: 's2', username: 'luis', role: 'Alumno'),
          userJson(id: 't1', username: 'profe', role: 'Profesor'),
        ]
        ..classes = [
          {'id': 1, 'nombre': '1A'},
        ];
      final session = await _admin(api);
      await _mountRouter(
        tester,
        GoRouter(
          initialLocation: '/admin/classes',
          routes: [
            GoRoute(
              path: '/admin/classes',
              builder: (_, _) => const ClassesScreen(),
            ),
          ],
        ),
        session: session,
      );
      await tester.pumpAndSettle();

      expect(find.text('Clase: 1A'), findsOneWidget);
      expect(find.text('Alumnos sin clase: 1'), findsOneWidget);

      await tester.tap(find.text('Nueva clase'));
      await tester.pumpAndSettle();
      expect(find.text('Nueva clase'), findsWidgets);
      await tester.enterText(find.byType(TextFormField), '2B');
      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();

      expect(api.createdClasses, ['2B']);
      expect(find.text('Miembros de 2B'), findsOneWidget);
    });

    testWidgets('muestra error y reintenta', (tester) async {
      final api = FakeApiClient()
        ..users = [userJson(id: 'a1', username: 'admin', role: 'Admin')]
        ..errors['getClasses'] =
            ApiException('No hay clases disponibles', statusCode: 500);
      final session = await _admin(api);
      await _mountRouter(
        tester,
        GoRouter(
          initialLocation: '/admin/classes',
          routes: [
            GoRoute(
              path: '/admin/classes',
              builder: (_, _) => const ClassesScreen(),
            ),
          ],
        ),
        session: session,
      );
      await tester.pumpAndSettle();

      expect(find.text('No hay clases disponibles'), findsOneWidget);
      api.errors.remove('getClasses');
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Todavía no hay clases. Pulsa "Nueva clase" para crear la primera.'),
        findsOneWidget,
      );
    });
  });

  group('ActivitiesScreen', () {
    GoRouter routerFor() => GoRouter(
          initialLocation: '/activities',
          routes: [
            GoRoute(
              path: '/activities',
              builder: (_, _) => const ActivitiesScreen(),
            ),
            GoRoute(
              path: '/agenda',
              builder: (_, _) => const Scaffold(body: Text('agenda')),
            ),
          ],
        );

    testWidgets('alumno ve pendientes y en la pestaña completadas las hechas',
        (tester) async {
      final api = FakeApiClient();
      api.activitiesByStudent['s1'] = [
        activityJson(id: 1, descripcion: 'Pendiente', completa: false),
        activityJson(id: 2, descripcion: 'Hecha', completa: true),
      ];
      final session = await _student(api);
      await _mountRouter(tester, routerFor(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('Pendiente'), findsOneWidget);
      expect(find.text('Hecha'), findsNothing);

      await tester.tap(find.text('Tareas completadas'));
      await tester.pumpAndSettle();
      expect(find.text('Hecha'), findsOneWidget);
      expect(find.text('Pendiente'), findsNothing);
    });

    testWidgets('muestra error y permite reintentar', (tester) async {
      final api = FakeApiClient()
        ..errors['getActivities'] =
            ApiException('Fallo al leer tareas', statusCode: 500);
      final session = await _student(api);
      await _mountRouter(tester, routerFor(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('Fallo al leer tareas'), findsOneWidget);
      api.errors.remove('getActivities');
      api.activitiesByStudent['s1'] = [
        activityJson(id: 1, descripcion: 'Nueva tarea'),
      ];
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Nueva tarea'), findsOneWidget);
    });
  });

  group('AgendaScreen', () {
    GoRouter routerFor() => GoRouter(
          initialLocation: '/agenda',
          routes: [
            GoRoute(path: '/agenda', builder: (_, _) => const AgendaScreen()),
            GoRoute(
              path: '/tutor',
              builder: (_, _) => const Scaffold(body: Text('tutor')),
            ),
          ],
        );

    testWidgets('muestra error y luego la actividad del día', (tester) async {
      final api = FakeApiClient()
        ..errors['getActivities'] =
            ApiException('Fallo en agenda', statusCode: 500);
      final session = await _student(api);
      await _mountRouter(tester, routerFor(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('Fallo en agenda'), findsOneWidget);

      api.errors.remove('getActivities');
      final today = DateTime.now();
      api.activitiesByStudent['s1'] = [
        activityJson(
          id: 1,
          descripcion: 'Reunión de equipo',
          fechaInicio: _iso(today, 0, 0),
          fechaFin: _iso(today, 23, 59),
        ),
      ];
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Reunión de equipo'), findsWidgets);
    });
  });
}
