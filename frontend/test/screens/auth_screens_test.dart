import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mai/api/api_client.dart';
import 'package:mai/screens/login_pictograms_screen.dart';
import 'package:mai/screens/login_staff_screen.dart';
import 'package:mai/screens/login_student_screen.dart';
import 'package:mai/screens/login_username_screen.dart';
import 'package:mai/screens/welcome_screen.dart';
import 'package:mai/router.dart';
import 'package:mai/state/session.dart';

import '../helpers/fakes.dart';

GoRouter _router(
  String initial,
  List<RouteBase> routes,
) =>
    GoRouter(initialLocation: initial, routes: routes);

void main() {
  testWidgets('WelcomeScreen muestra saludo y navega a /home',
      (tester) async {
    final router = _router('/welcome', [
      GoRoute(
        path: '/welcome',
        builder: (_, _) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('inicio alumno')),
      ),
    ]);

    await pumpRouterWithProviders(tester, router);

    expect(find.text('¡Bienvenido a tu agenda!'), findsOneWidget);
    expect(find.text('Continuar a tus tareas'), findsOneWidget);

    await tester.tap(find.text('Continuar a tus tareas'));
    await tester.pumpAndSettle();
    expect(find.text('inicio alumno'), findsOneWidget);
  });

  testWidgets('LoginStudentScreen ofrece usuario y pictogramas',
      (tester) async {
    final router = _router('/login', [
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginStudentScreen(),
        routes: [
          GoRoute(
            path: 'username',
            builder: (_, _) => const Scaffold(body: Text('login usuario')),
          ),
          GoRoute(
            path: 'pictograms',
            builder: (_, _) => const Scaffold(body: Text('login pictos')),
          ),
        ],
      ),
    ]);

    await pumpRouterWithProviders(tester, router);

    expect(find.text('¡Hola! ¿Quién eres?'), findsOneWidget);
    expect(find.text('Con mi usuario'), findsOneWidget);
    expect(find.text('Con pictogramas'), findsOneWidget);

    await tester.tap(find.text('Con mi usuario'));
    await tester.pumpAndSettle();
    expect(find.text('login usuario'), findsOneWidget);
  });

  testWidgets('LoginStudentScreen navega a pictogramas', (tester) async {
    final router = _router('/login', [
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginStudentScreen(),
        routes: [
          GoRoute(
            path: 'pictograms',
            builder: (_, _) => const Scaffold(body: Text('login pictos')),
          ),
        ],
      ),
    ]);

    await pumpRouterWithProviders(tester, router);

    await tester.tap(find.text('Con pictogramas'));
    await tester.pumpAndSettle();
    expect(find.text('login pictos'), findsOneWidget);
  });

  testWidgets('LoginStaffScreen valida campos vacíos', (tester) async {
    final session = Session(FakeApiClient());
    await pumpWithProviders(
      tester,
      const LoginStaffScreen(),
      session: session,
    );

    expect(find.text('¡Bienvenido!\nInicia sesión:'), findsOneWidget);

    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();

    expect(find.text('Escribe tu usuario.'), findsOneWidget);
    expect(find.text('Escribe tu contraseña.'), findsOneWidget);
    expect(session.loggedIn, isFalse);
  });

  testWidgets('LoginStaffScreen inicia sesión correctamente', (tester) async {
    final api = FakeApiClient();
    api.usersById['t1'] = userJson(
      id: 't1',
      username: 'profe',
      role: 'Profesor',
    );
    api.meResponse = {'id': 't1', 'username': 'profe', 'isAdmin': false};
    final session = Session(api);

    await pumpWithProviders(
      tester,
      const LoginStaffScreen(),
      session: session,
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'profe');
    await tester.enterText(find.byType(TextFormField).at(1), 'clave');
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();

    expect(session.loggedIn, isTrue);
    expect(session.user?.username, 'profe');
    expect(api.calls, contains('login:profe:clave'));
  });

  testWidgets('LoginStaffScreen muestra el error de la API', (tester) async {
    final api = FakeApiClient();
    api.errors['login'] = ApiException(
      'Revisa tu usuario y tu contraseña e inténtalo otra vez.',
      statusCode: 401,
    );
    final session = Session(api);

    await pumpWithProviders(
      tester,
      const LoginStaffScreen(),
      session: session,
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'profe');
    await tester.enterText(find.byType(TextFormField).at(1), 'mal');
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();

    expect(
      find.text('Revisa tu usuario y tu contraseña e inténtalo otra vez.'),
      findsOneWidget,
    );
    expect(session.loggedIn, isFalse);
  });

  testWidgets('LoginStaffScreen permite mostrar la contraseña',
      (tester) async {
    await pumpWithProviders(tester, const LoginStaffScreen());

    bool isObscured() => tester
        .widget<EditableText>(find.descendant(
          of: find.byType(TextFormField).at(1),
          matching: find.byType(EditableText),
        ))
        .obscureText;
    expect(isObscured(), isTrue);
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(isObscured(), isFalse);
  });

  testWidgets('LoginUsernameScreen pide usuario y contraseña', (tester) async {
    final session = Session(FakeApiClient());
    await pumpWithProviders(
      tester,
      const LoginUsernameScreen(),
      session: session,
    );

    expect(find.text('Escribe tu usuario'), findsOneWidget);
    await tester.tap(find.text('Entrar'));
    await tester.pump();

    expect(find.text('Escribe tu usuario y tu contraseña.'), findsOneWidget);
    expect(session.loggedIn, isFalse);
  });

  testWidgets('LoginUsernameScreen inicia sesión con usuario y contraseña',
      (tester) async {
    final api = FakeApiClient();
    api.usersById['s1'] = userJson(
      id: 's1',
      username: 'ana',
      role: 'Alumno',
      accessibility: {'alumno_pictogramas': false},
    );
    api.meResponse = {
      'id': 's1',
      'username': 'ana',
      'isAdmin': false,
    };
    final session = Session(api);

    await pumpWithProviders(
      tester,
      const LoginUsernameScreen(),
      session: session,
    );

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), ' ana ');
    await tester.enterText(fields.at(1), '1234');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(session.loggedIn, isTrue);
    expect(api.calls, contains('login:ana:1234'));
  });

  testWidgets('LoginUsernameScreen muestra error de API', (tester) async {
    final api = FakeApiClient();
    api.errors['login'] = ApiException('Credenciales malas', statusCode: 401);
    final session = Session(api);

    await pumpWithProviders(
      tester,
      const LoginUsernameScreen(),
      session: session,
    );

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'ana');
    await tester.enterText(fields.at(1), 'mal');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(find.text('Credenciales malas'), findsOneWidget);
  });

  testWidgets('LoginPictogramsScreen muestra el primer paso y el crédito',
      (tester) async {
    final session = Session(FakeApiClient());
    await pumpWithProviders(
      tester,
      const LoginPictogramsScreen(),
      session: session,
    );

    expect(find.text('Elige tu pictograma'), findsOneWidget);
    expect(find.textContaining('Pictogramas: Sergio Palao'), findsOneWidget);
    expect(find.text('Siguiente'), findsOneWidget);
    // Al no haber elegido pictograma, el botón está deshabilitado.
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Siguiente'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('el router de la app arranca en el login del alumno',
      (tester) async {
    final session = Session(FakeApiClient());
    final router = buildRouter(session);
    await pumpRouterWithProviders(tester, router, session: session);

    expect(find.text('¡Hola! ¿Quién eres?'), findsOneWidget);
  });
}
