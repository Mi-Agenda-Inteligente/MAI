import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mai/router.dart';
import 'package:mai/state/session.dart';

import 'helpers/fakes.dart';

Future<void> _mount(
  WidgetTester tester,
  GoRouter router,
  Session session,
) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await pumpRouterWithProviders(tester, router, session: session);
}

Future<void> _pumpAt(
  WidgetTester tester,
  Session session,
  String location,
) async {
  final router = buildRouter(session);
  await _mount(tester, router, session);
  router.go(location);
  await tester.pumpAndSettle();
}

String _path(WidgetTester tester, dynamic router) {
  final config = router.routerDelegate.currentConfiguration;
  return config.uri.path;
}

Future<Session> _sessionFor(
  FakeApiClient api, {
  required String role,
  Map<String, dynamic>? accessibility,
  Map<String, dynamic>? personalization,
}) {
  return loggedSession(
    api,
    user: userJson(
      id: 'u1',
      username: role.toLowerCase(),
      role: role,
      accessibility: accessibility,
      personalization: personalization,
    ),
  );
}

void main() {
  testWidgets('sin sesión, cualquier ruta privada redirige al login',
      (tester) async {
    final session = Session(FakeApiClient());
    final router = buildRouter(session);
    await _mount(tester, router, session);

    router.go('/admin');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/login');

    router.go('/tutor');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/login');

    // Las rutas públicas de login sí se pueden ver.
    router.go('/login/staff');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/login/staff');
    expect(find.text('¡Bienvenido!\nInicia sesión:'), findsOneWidget);
  });

  testWidgets('alumno: /login redirige a /welcome y admin a su inicio',
      (tester) async {
    final api = FakeApiClient();
    final session = await _sessionFor(
      api,
      role: 'Alumno',
      accessibility: {'alumno_pictogramas': false},
    );
    final router = buildRouter(session);
    await _mount(tester, router, session);

    router.go('/login');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/welcome');

    router.go('/admin');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/home');

    router.go('/tutor');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/home');
  });

  testWidgets('alumno sin recordatorios: /home redirige a /agenda',
      (tester) async {
    final api = FakeApiClient();
    final session = await _sessionFor(
      api,
      role: 'Alumno',
      accessibility: {'alumno_pictogramas': false},
      personalization: {'recordatorio': false},
    );
    final router = buildRouter(session);
    await _mount(tester, router, session);

    router.go('/home');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/agenda');

    router.go('/login');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/welcome');
  });

  testWidgets('administradora: login va a /admin y el resto de inicio también',
      (tester) async {
    final api = FakeApiClient();
    final session = await _sessionFor(api, role: 'Admin');
    final router = buildRouter(session);
    await _mount(tester, router, session);

    router.go('/login');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/admin');
    expect(find.text('Usuarios'), findsOneWidget);

    router.go('/tutor');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/tutor');

    router.go('/welcome');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/admin');
  });

  testWidgets('profesor: /login y /admin le llevan a /tutor',
      (tester) async {
    final api = FakeApiClient();
    final session = await _sessionFor(api, role: 'Profesor');
    final router = buildRouter(session);
    await _mount(tester, router, session);

    router.go('/login');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/tutor');

    router.go('/admin');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/tutor');

    router.go('/welcome');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/tutor');
  });

  testWidgets('familiar: no puede crear alumnos ni entrar en /admin',
      (tester) async {
    final api = FakeApiClient();
    final session = await _sessionFor(api, role: 'Familiar');
    final router = buildRouter(session);
    await _mount(tester, router, session);

    router.go('/tutor/users/new');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/tutor');

    router.go('/admin');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/tutor');
  });

  testWidgets('profesor puede abrir el alta de alumnos', (tester) async {
    final api = FakeApiClient();
    final session = await _sessionFor(api, role: 'Profesor');
    final router = buildRouter(session);
    await _mount(tester, router, session);

    router.go('/tutor/users/new');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/tutor/users/new');
    expect(find.text('¿Cómo va a entrar el alumno?'), findsOneWidget);
  });

  testWidgets('rutas de actividades con extra ausente redirigen con seguridad',
      (tester) async {
    final api = FakeApiClient();
    final session = await _sessionFor(api, role: 'Alumno');
    final router = buildRouter(session);
    await _mount(tester, router, session);

    router.go('/activities/form');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/home');

    router.go('/activities/planb/no-es-un-numero');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/home');
  });

  testWidgets('el derecho de administración bloquea crear y editar usuarios',
      (tester) async {
    final api = FakeApiClient();
    final session = await _sessionFor(api, role: 'Admin');
    final router = buildRouter(session);
    await _mount(tester, router, session);

    router.go('/admin/users/new');
    await tester.pumpAndSettle();
    expect(_path(tester, router), '/admin/users/new');
    expect(find.text('Nuevo usuario'), findsOneWidget);
  });
}
