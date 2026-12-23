import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mai/api/api_client.dart';
import 'package:mai/models/accessibility_personalization_options.dart';
import 'package:mai/models/app_user.dart';
import 'package:mai/screens/completed_activities_screen.dart';
import 'package:mai/screens/student_accessibility_screen.dart';
import 'package:mai/screens/student_personalization_screen.dart';
import 'package:mai/screens/student_tutors_screen.dart';
import 'package:mai/screens/user_edit_screen.dart';
import 'package:mai/screens/user_form_screen.dart';
import 'package:mai/screens/users_list_screen.dart';
import 'package:mai/state/session.dart';

import '../helpers/fakes.dart';

Future<void> _mount(
  WidgetTester tester,
  Widget child, {
  required Session session,
}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await pumpWithProviders(tester, child, session: session);
}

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

Future<Session> _adminSession(FakeApiClient api) => loggedSession(
      api,
      user: userJson(id: 'a1', username: 'admin', role: 'Admin'),
    );

Future<Session> _studentSession(
  FakeApiClient api, {
  Map<String, dynamic>? accessibility,
  Map<String, dynamic>? personalization,
}) =>
    loggedSession(
      api,
      user: userJson(
        id: 's1',
        username: 'ana',
        role: 'Alumno',
        accessibility: accessibility,
        personalization: personalization,
      ),
    );

void main() {
  group('UsersListScreen', () {
    testWidgets('muestra usuarios, busca y filtra', (tester) async {
      final api = FakeApiClient()
        ..users = [
          userJson(id: 'a1', username: 'admin', role: 'Admin'),
          userJson(
            id: 's1',
            username: 'ana',
            role: 'Alumno',
            classes: ['1A'],
          ),
          userJson(id: 't1', username: 'profe', role: 'Profesor'),
        ];
      final session = await _adminSession(api);
      await _mount(tester, const UsersListScreen(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('Usuario: admin'), findsOneWidget);
      expect(find.text('Usuario: ana'), findsOneWidget);
      expect(find.text('Usuario: profe'), findsOneWidget);
      expect(find.text('Clases: 1A'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'an');
      await tester.pump();
      expect(find.text('Usuario: ana'), findsOneWidget);
      expect(find.text('Usuario: profe'), findsNothing);

      await tester.enterText(find.byType(TextField), 'nadie');
      await tester.pump();
      expect(find.text('No hay usuarios que coincidan.'), findsOneWidget);
    });

    testWidgets('no permite borrarse a sí misma pero sí a otros',
        (tester) async {
      final api = FakeApiClient()
        ..users = [
          userJson(id: 'a1', username: 'admin', role: 'Admin'),
          userJson(id: 's1', username: 'ana', role: 'Alumno'),
        ];
      final session = await _adminSession(api);
      await _mount(tester, const UsersListScreen(), session: session);
      await tester.pumpAndSettle();

      expect(
        find.byTooltip('No se puede eliminar a admin'),
        findsOneWidget,
      );
      expect(find.byTooltip('Eliminar a admin'), findsNothing);

      await tester.tap(find.byTooltip('Eliminar a ana'));
      await tester.pumpAndSettle();
      expect(find.text('¿Eliminar a ana para siempre?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();

      expect(api.deletedUsers, ['s1']);
      expect(find.text('Usuario: ana'), findsNothing);
    });

    testWidgets('muestra error de carga y reintenta', (tester) async {
      final api = FakeApiClient()
        ..errors['getUsers'] =
            ApiException('No puedo cargar usuarios', statusCode: 500);
      final session = await _adminSession(api);
      await _mount(tester, const UsersListScreen(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('No puedo cargar usuarios'), findsOneWidget);
      api.errors.remove('getUsers');
      api.users = [userJson(id: 's1', username: 'ana', role: 'Alumno')];
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Usuario: ana'), findsOneWidget);
    });
  });

  group('UserFormScreen', () {
    GoRouter formRouter() => GoRouter(
          initialLocation: '/admin/users/new',
          routes: [
            GoRoute(
              path: '/admin',
              builder: (_, _) => const Scaffold(body: Text('lista usuarios')),
              routes: [
                GoRoute(
                  path: 'users/new',
                  builder: (_, _) => const UserFormScreen(),
                ),
              ],
            ),
          ],
        );

    testWidgets('valida rol, usuario y contraseña', (tester) async {
      final api = FakeApiClient();
      final session = await _adminSession(api);
      await _mountRouter(tester, formRouter(), session: session);

      expect(find.text('Nuevo usuario'), findsOneWidget);
      await tester.tap(find.text('Crear usuario'));
      await tester.pumpAndSettle();

      expect(find.text('Elige un rol.'), findsOneWidget);
      expect(find.text('Escribe un nombre de usuario.'), findsOneWidget);
      expect(find.text('Escribe una contraseña.'), findsOneWidget);
      expect(api.createdUsers, isEmpty);
    });

    testWidgets('crea un usuario no alumno y vuelve al listado',
        (tester) async {
      final api = FakeApiClient();
      final session = await _adminSession(api);
      await _mountRouter(tester, formRouter(), session: session);

      await tester.tap(find.byType(DropdownButtonFormField<UserRole>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profesor').last);
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'profe2');
      await tester.enterText(fields.at(1), 'clave123');
      await tester.tap(find.text('Crear usuario'));
      await tester.pumpAndSettle();

      expect(api.createdUsers, [
        {
          'username': 'profe2',
          'password': 'clave123',
          'role': 'Profesor',
          'foto': null,
          'accessibilityOptions': null,
        },
      ]);
      expect(find.text('lista usuarios'), findsOneWidget);
    });

    testWidgets('avisa si el nombre de usuario ya existe', (tester) async {
      final api = FakeApiClient()
        ..users = [userJson(id: 't1', username: 'profe', role: 'Profesor')];
      final session = await _adminSession(api);
      await _mountRouter(tester, formRouter(), session: session);

      await tester.tap(find.byType(DropdownButtonFormField<UserRole>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profesor').last);
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'PROFE');
      await tester.enterText(fields.at(1), 'clave');
      await tester.tap(find.text('Crear usuario'));
      await tester.pumpAndSettle();

      expect(
        find.text('Ya existe un usuario con ese nombre. Prueba con otro.'),
        findsOneWidget,
      );
      expect(api.createdUsers, isEmpty);
    });

    testWidgets('modo profesor muestra el selector de credenciales',
        (tester) async {
      final api = FakeApiClient();
      final session = await _adminSession(api);
      await _mount(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const UserFormScreen(studentOnly: true),
                  ),
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
        session: session,
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      expect(find.text('¿Cómo va a entrar el alumno?'), findsOneWidget);
      expect(find.text('Con pictogramas'), findsOneWidget);
      expect(find.text('Con texto'), findsOneWidget);

      await tester.tap(find.text('Con texto'));
      await tester.pumpAndSettle();
      expect(find.text('Crear usuario'), findsNothing);
      expect(find.text('Siguiente'), findsOneWidget);
    });
  });

  group('UserEditScreen', () {
    GoRouter editRouter(String id) => GoRouter(
          initialLocation: '/admin/users/$id/edit',
          routes: [
            GoRoute(
              path: '/admin',
              builder: (_, _) => const Scaffold(body: Text('lista usuarios')),
              routes: [
                GoRoute(
                  path: 'users/:id/edit',
                  builder: (_, state) =>
                      UserEditScreen(userId: state.pathParameters['id']!),
                ),
              ],
            ),
          ],
        );

    testWidgets('carga el usuario y guarda cambios de nombre y rol',
        (tester) async {
      final api = FakeApiClient();
      api.usersById['s1'] = userJson(
        id: 's1',
        username: 'ana',
        role: 'Alumno',
        classes: ['1A'],
      );
      final session = await _adminSession(api);
      await _mountRouter(tester, editRouter('s1'), session: session);
      await tester.pumpAndSettle();

      expect(find.text('Editar usuario'), findsOneWidget);
      final username = tester.widget<TextFormField>(
        find.byType(TextFormField).first,
      );
      expect(username.controller?.text, 'ana');

      await tester.tap(find.byType(DropdownButtonFormField<UserRole>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profesor').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'ana2');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      expect(api.changedRoles, [
        {'id': 's1', 'role': 'Profesor'},
      ]);
      expect(api.updatedUsers.single['username'], 'ana2');
      expect(find.text('lista usuarios'), findsOneWidget);
    });

    testWidgets('sin cambios vuelve atrás sin llamar a la API',
        (tester) async {
      final api = FakeApiClient();
      api.usersById['s1'] =
          userJson(id: 's1', username: 'ana', role: 'Profesor');
      final session = await _adminSession(api);
      await _mountRouter(tester, editRouter('s1'), session: session);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      expect(api.changedRoles, isEmpty);
      expect(api.updatedUsers, isEmpty);
      expect(find.text('lista usuarios'), findsOneWidget);
    });

    testWidgets('muestra error de carga y reintenta', (tester) async {
      final api = FakeApiClient();
      final session = await _adminSession(api);
      await _mountRouter(tester, editRouter('s1'), session: session);
      await tester.pumpAndSettle();

      expect(find.text('No se ha encontrado lo que buscas.'), findsOneWidget);

      api.usersById['s1'] =
          userJson(id: 's1', username: 'ana', role: 'Profesor');
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Editar usuario'), findsOneWidget);
    });
  });

  group('Flujo de accesibilidad y personalización', () {
    testWidgets('valida, reúne opciones y confirma al final', (tester) async {
      Map<String, dynamic>? confirmed;
      final api = FakeApiClient();
      final session = await _adminSession(api);

      final router = GoRouter(
        initialLocation: '/flow',
        routes: [
          GoRoute(
            path: '/flow',
            builder: (_, _) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () {
                    context.push<bool>(
                      '/flow/accessibility',
                      extra: AccessibilityArgs(
                        username: 'alumno1',
                        confirmLabel: 'Crear alumno',
                        onConfirm: (options) async {
                          confirmed = Map<String, dynamic>.from(options);
                        },
                      ),
                    );
                  },
                  child: const Text('iniciar'),
                ),
              ),
            ),
            routes: [
              GoRoute(
                path: 'accessibility',
                builder: (_, state) => StudentAccessibilityScreen(
                  args: state.extra as AccessibilityArgs,
                ),
                routes: [
                  GoRoute(
                    path: 'personalization',
                    builder: (_, state) => StudentPersonalizationScreen(
                      args: state.extra as PersonalizationArgs,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      await _mountRouter(tester, router, session: session);
      await tester.tap(find.text('iniciar'));
      await tester.pumpAndSettle();
      expect(find.text('Opciones de accesibilidad'), findsOneWidget);
      expect(
        find.textContaining('Elige las opciones de accesibilidad de alumno1'),
        findsOneWidget,
      );

      // Sin elegir nada no deja avanzar y muestra los errores de validación.
      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('Elige Sí o No.'), findsWidgets);
      expect(find.text('Opciones de personalización'), findsNothing);

      Future<void> choose(int index, String value) async {
        await tester.tap(
          find.byType(DropdownButtonFormField<AccessibilityValue>).at(index),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(value).last);
        await tester.pumpAndSettle();
      }

      await choose(0, 'Avanzado');
      await choose(1, 'Sí');
      await choose(2, 'No');
      await choose(3, 'No');
      await tester.ensureVisible(find.text('Siguiente'));
      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();

      expect(find.text('Opciones de personalización'), findsOneWidget);
      expect(find.text('Crear alumno'), findsOneWidget);
      await tester.tap(find.text('Crear alumno'));
      await tester.pumpAndSettle();

      expect(confirmed, {
        'independencia': true,
        'menos_estimulos': true,
        'alumno_pictogramas': false,
        'contraste_alto': false,
        'confeti': false,
        'tamano_letra': false,
        'tema': 'azul',
        'recordatorio': true,
      });
      expect(find.text('iniciar'), findsOneWidget);
    });

    testWidgets('personalización bloquea confeti con menos estímulos y admite cambios',
        (tester) async {
      Map<String, dynamic>? confirmed;
      final api = FakeApiClient();
      final session = await _adminSession(api);

      final router = GoRouter(
        initialLocation: '/inicio',
        routes: [
          GoRoute(
            path: '/inicio',
            builder: (_, _) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () {
                    context.push<bool>(
                      '/inicio/personalization',
                      extra: PersonalizationArgs(
                        username: 'alumno1',
                        confirmLabel: 'Guardar alumno',
                        initialPersonalization: const {
                          'confeti': true,
                          'recordatorio': false,
                        },
                        lessStimuli: true,
                        highContrast: false,
                        onConfirm: (options) async {
                          confirmed = Map<String, dynamic>.from(options);
                        },
                      ),
                    );
                  },
                  child: const Text('ir'),
                ),
              ),
            ),
            routes: [
              GoRoute(
                path: 'personalization',
                builder: (_, state) => StudentPersonalizationScreen(
                  args: state.extra as PersonalizationArgs,
                ),
              ),
            ],
          ),
        ],
      );

      await _mountRouter(tester, router, session: session);
      await tester.tap(find.text('ir'));
      await tester.pumpAndSettle();

      // El interruptor de confeti está desactivado por menos estímulos.
      final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
      expect(switches[0].value, isFalse);
      expect(switches[0].onChanged, isNull);
      expect(switches[2].value, isFalse); // recordatorio
      expect(switches[2].onChanged, isNotNull);

      // Activar letra grande y recordatorio.
      await tester.tap(find.byType(Switch).at(1));
      await tester.pump();
      await tester.tap(find.byType(Switch).at(2));
      await tester.pump();
      expect(
        find.text('Así se verá el texto de alumno1.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Guardar alumno'));
      await tester.pumpAndSettle();

      expect(confirmed, {
        'confeti': false,
        'tamano_letra': true,
        'tema': 'azul',
        'recordatorio': true,
      });
    });

    testWidgets('personalización con contraste alto ofrece temas HC y muestra error API',
        (tester) async {
      final api = FakeApiClient();
      final session = await _adminSession(api);
      final router = GoRouter(
        initialLocation: '/inicio',
        routes: [
          GoRoute(
            path: '/inicio',
            builder: (_, _) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () {
                    context.push<bool>(
                      '/inicio/personalization',
                      extra: PersonalizationArgs(
                        username: 'alumno1',
                        confirmLabel: 'Crear alumno',
                        lessStimuli: false,
                        highContrast: true,
                        onConfirm: (options) async {
                          throw ApiException('Fallo al guardar', statusCode: 500);
                        },
                      ),
                    );
                  },
                  child: const Text('ir'),
                ),
              ),
            ),
            routes: [
              GoRoute(
                path: 'personalization',
                builder: (_, state) => StudentPersonalizationScreen(
                  args: state.extra as PersonalizationArgs,
                ),
              ),
            ],
          ),
        ],
      );

      tester.platformDispatcher.textScaleFactorTestValue = 0.9;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _mountRouter(tester, router, session: session);
      await tester.tap(find.text('ir'));
      await tester.pumpAndSettle();

      // El tema mostrado debe ser uno de contraste alto.
      expect(find.text('Contraste Azul'), findsOneWidget);

      await tester.tap(find.text('Crear alumno'));
      await tester.pumpAndSettle();
      expect(find.text('Fallo al guardar'), findsOneWidget);
      expect(find.text('Opciones de personalización'), findsOneWidget);
    });
  });

  group('StudentTutorsScreen', () {
    testWidgets('carga candidatos, filtra y asigna un tutor', (tester) async {
      final api = FakeApiClient()
        ..users = [
          userJson(id: 't1', username: 'profe', role: 'Profesor'),
          userJson(id: 'f1', username: 'fam', role: 'Familiar'),
          userJson(id: 's1', username: 'ana', role: 'Alumno'),
        ];
      final session = await _adminSession(api);
      final router = GoRouter(
        initialLocation: '/admin/users/s1/tutors',
        routes: [
          GoRoute(
            path: '/admin',
            builder: (_, _) => const Scaffold(body: Text('admin')),
            routes: [
              GoRoute(
                path: 'users/:id/tutors',
                builder: (_, state) => const StudentTutorsScreen(
                  studentName: 'ana',
                ),
              ),
            ],
          ),
        ],
      );
      await _mountRouter(tester, router, session: session);
      await tester.pumpAndSettle();

      expect(find.text('Tutores de ana'), findsOneWidget);
      expect(find.text('Añadir tutor'), findsOneWidget);

      await tester.tap(find.text('Añadir tutor'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('profe'), findsOneWidget);
      expect(find.text('fam'), findsOneWidget);
      expect(find.text('ana'), findsNothing);

      await tester.enterText(find.byType(TextField), 'fa');
      await tester.pump();
      expect(find.text('fam'), findsOneWidget);
      expect(find.text('profe'), findsNothing);

      await tester.tap(find.text('fam'));
      await tester.pumpAndSettle();

      expect(api.assignedStudents, [
        {'studentId': 's1', 'tutorId': 'f1'},
      ]);
      expect(find.text('fam ya es tutor.'), findsOneWidget);
    });

    testWidgets('muestra aviso si no quedan candidatos', (tester) async {
      final api = FakeApiClient();
      final session = await _adminSession(api);
      final router = GoRouter(
        initialLocation: '/admin/users/s1/tutors',
        routes: [
          GoRoute(
            path: '/admin',
            builder: (_, _) => const Scaffold(body: Text('admin')),
            routes: [
              GoRoute(
                path: 'users/:id/tutors',
                builder: (_, _) =>
                    const StudentTutorsScreen(studentName: 'ana'),
              ),
            ],
          ),
        ],
      );
      await _mountRouter(tester, router, session: session);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Añadir tutor'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text('No hay tutores que se puedan añadir.'),
        findsOneWidget,
      );
    });
  });

  group('CompletedActivitiesScreen', () {
    testWidgets('muestra solo las actividades completadas', (tester) async {
      final api = FakeApiClient();
      api.activitiesByStudent['s1'] = [
        activityJson(
          id: 1,
          descripcion: 'Tarea hecha\nDescripción',
          completa: true,
          fechaInicio: '2026-11-04T08:00:00',
          fechaFin: '2026-11-04T09:00:00',
        ),
        activityJson(
          id: 2,
          descripcion: 'Tarea pendiente',
          completa: false,
        ),
      ];
      final session = await _studentSession(
        api,
        accessibility: {'alumno_pictogramas': false},
      );
      await _mount(
        tester,
        const CompletedActivitiesScreen(),
        session: session,
      );
      await tester.pumpAndSettle();

      expect(find.text('Tareas completadas'), findsOneWidget);
      expect(find.text('Tarea hecha'), findsOneWidget);
      expect(find.text('Descripción'), findsOneWidget);
      expect(find.text('Tarea pendiente'), findsNothing);
      expect(find.text('04/11/26'), findsOneWidget);
    });

    testWidgets('muestra estado vacío', (tester) async {
      final api = FakeApiClient();
      final session = await _studentSession(
        api,
        accessibility: {'alumno_pictogramas': false},
      );
      await _mount(
        tester,
        const CompletedActivitiesScreen(),
        session: session,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Todavía no has completado ninguna tarea.'),
        findsOneWidget,
      );
    });

    testWidgets('muestra error y permite reintentar', (tester) async {
      final api = FakeApiClient()
        ..errors['getActivities'] =
            ApiException('Fallo de agenda', statusCode: 500);
      final session = await _studentSession(
        api,
        accessibility: {'alumno_pictogramas': false},
      );
      await _mount(
        tester,
        const CompletedActivitiesScreen(),
        session: session,
      );
      await tester.pumpAndSettle();
      expect(find.text('Fallo de agenda'), findsOneWidget);

      api.errors.remove('getActivities');
      api.activitiesByStudent['s1'] = [
        activityJson(id: 3, descripcion: 'Hecha', completa: true),
      ];
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Hecha'), findsOneWidget);
    });
  });
}
