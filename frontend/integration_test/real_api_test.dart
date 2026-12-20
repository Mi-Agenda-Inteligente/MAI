// Tests de integración contra la API real en http://localhost:3000.
//
// Requisitos:
//   1. Arrancar el backend: `cargo run --manifest-path api/Cargo.toml`
//   2. Ejecutar desde `frontend/`:
//      `flutter test integration_test/real_api_test.dart`
//
// La API crea al arrancar los usuarios demo `admin` / `123456` y
// `profesor` / `123456`. Los datos que crean estos tests usan nombres únicos
// y se eliminan al terminar (también si el test falla).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mai/api/api_client.dart';
import 'package:mai/main.dart';
import 'package:mai/models/app_user.dart';

const _adminUser = 'admin';
const _adminPassword = '123456';
const _teacherUser = 'profesor';
const _teacherPassword = '123456';

String _two(int n) => n.toString().padLeft(2, '0');

String _iso(DateTime d, int hour, int minute) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)}T${_two(hour)}:${_two(minute)}:00';

Future<void> _pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(const MaiApp());
  await tester.pumpAndSettle();
}

Future<void> _go(WidgetTester tester, String location) async {
  final context = tester.element(find.byType(Scaffold).first);
  GoRouter.of(context).go(location);
  await tester.pumpAndSettle();
}

/// Espera a que aparezca un widget aunque la petición real tarde unos ms.
Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  expect(finder, findsWidgets);
}

/// Espera a que desaparezca un widget tras una petición real.
Future<void> _waitUntilGone(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isEmpty) return;
  }
  expect(finder, findsNothing);
}

Future<void> _deleteUserByUsername(String username) async {
  final api = ApiClient();
  try {
    await api.login(_adminUser, _adminPassword);
    final users = await api.getUsers(username: username);
    for (final user in users) {
      if (user['username'] == username && user['id'] is String) {
        await api.deleteUser(user['id'] as String);
      }
    }
  } catch (_) {
    // Limpieza best-effort: si la API no está disponible, el test ya falló.
  }
}

Future<String?> _userIdByUsername(String username) async {
  final api = ApiClient();
  await api.login(_adminUser, _adminPassword);
  final users = await api.getUsers(username: username);
  for (final user in users) {
    if (user['username'] == username) return user['id'] as String?;
  }
  return null;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('API real: admin crea y elimina un profesor desde la app',
      (tester) async {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final username = 'e2e_prof_$timestamp';

    await _pumpApp(tester);

    // Entrar por el login del personal.
    await _go(tester, '/login/staff');
    await tester.enterText(find.byType(TextFormField).at(0), _adminUser);
    await tester.enterText(find.byType(TextFormField).at(1), _adminPassword);
    await tester.tap(find.text('Iniciar sesión'));
    await _waitFor(tester, find.text('Usuarios'));
    await tester.pumpAndSettle();

    expect(find.text('Usuario: admin'), findsOneWidget);
    expect(find.text('Usuario: profesor'), findsOneWidget);

    try {
      // Crear un profesor nuevo con la API real.
      await tester.tap(find.text('Nuevo usuario'));
      await _waitFor(tester, find.text('Crear usuario'));
      await tester.tap(find.byType(DropdownButtonFormField<UserRole>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profesor').last);
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), username);
      await tester.enterText(fields.at(1), 'clave_e2e_123');
      await tester.tap(find.text('Crear usuario'));

      // Al volver al listado se recarga desde GET /users.
      await _waitFor(tester, find.text('Usuario: $username'), timeout: const Duration(seconds: 20));
      await tester.pumpAndSettle();
      expect(find.text('Usuario: $username'), findsOneWidget);

      // Comprobar directamente contra la API que existe con rol Profesor.
      final adminApi = ApiClient();
      final login = await adminApi.login(_adminUser, _adminPassword);
      expect(login['token'], isA<String>());
      final created = await adminApi.getUsers(username: username);
      expect(created, hasLength(1));
      expect(created.single['role'], 'Profesor');

      // Eliminar el profesor desde la interfaz.
      await tester.tap(find.byTooltip('Eliminar a $username'));
      await tester.pumpAndSettle();
      expect(find.text('¿Eliminar a $username para siempre?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));

      await _waitUntilGone(tester, find.text('Usuario: $username'));
      await tester.pumpAndSettle();
      expect(find.text('Usuario: $username'), findsNothing);
    } finally {
      await _deleteUserByUsername(username);
    }
  });

  testWidgets('API real: profesor inicia sesión y carga su inicio',
      (tester) async {
    await _pumpApp(tester);
    await _go(tester, '/login/staff');

    await tester.enterText(find.byType(TextFormField).at(0), _teacherUser);
    await tester.enterText(find.byType(TextFormField).at(1), _teacherPassword);
    await tester.tap(find.text('Iniciar sesión'));

    await _waitFor(tester, find.text('Hola, profesor'));
    await tester.pumpAndSettle();

    expect(find.text('Tus alumnos'), findsOneWidget);
    expect(find.text('Planes B'), findsOneWidget);
    expect(find.text('Tus clases'), findsOneWidget);

    await tester.tap(find.text('Salir'));
    await _waitFor(tester, find.text('¡Hola! ¿Quién eres?'));
  });

  testWidgets('API real: alumno creado por la API inicia sesión y ve su agenda',
      (tester) async {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final username = 'e2e_alum_$timestamp';
    const password = 'clave_e2e_123';

    final setupApi = ApiClient();
    await setupApi.login(_adminUser, _adminPassword);
    await setupApi.createUser(
      username: username,
      password: password,
      role: 'Alumno',
      accessibilityOptions: {
        'independencia': true,
        'menos_estimulos': true,
        'alumno_pictogramas': false,
        'contraste_alto': false,
        'confeti': false,
        'tamano_letra': false,
        'tema': 'azul',
        'recordatorio': true,
      },
    );

    String? studentId;
    int? activityId;
    try {
      studentId = await _userIdByUsername(username);
      expect(studentId, isNotNull);

      final today = DateTime.now();
      final tomorrow = today.add(const Duration(days: 1));
      final created = await setupApi.createActivity(
        studentId!,
        pictogramas: const [1, 2],
        start: _iso(today, 0, 0),
        end: _iso(tomorrow, 23, 59),
        description: 'Actividad E2E API real\nCreada para el test',
      );
      activityId = (created['id'] as num).toInt();

      await _pumpApp(tester);
      await tester.tap(find.text('Con mi usuario'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), username);
      await tester.enterText(find.byType(TextField).at(1), password);
      await tester.tap(find.text('Entrar'));

      await _waitFor(tester, find.text('Bienvenido a tu agenda'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar a tus tareas'));

      await _waitFor(tester, find.text('Estas son tus próximas actividades:'));
      await _waitFor(tester, find.text('Actividad E2E API real'));
      await tester.pumpAndSettle();

      expect(find.text('Actividad E2E API real'), findsOneWidget);

      // Pestaña Hoy: la actividad de hoy aparece en la agenda real.
      await tester.tap(find.text('Hoy'));
      await _waitFor(tester, find.text('HOY'));
      await _waitFor(tester, find.text('Actividad E2E API real'));
      expect(find.text('Actividad E2E API real'), findsWidgets);

      // Pestaña Semana.
      await tester.tap(find.text('Semana'));
      await _waitFor(tester, find.byTooltip('Día anterior'));
      expect(find.byTooltip('Día siguiente'), findsOneWidget);

      // Pestaña Completadas: todavía no hay ninguna.
      await tester.tap(find.text('Completadas'));
      await _waitFor(tester, find.text('Tareas completadas'));
      await _waitFor(tester, find.text('Todavía no has completado ninguna tarea.'));

      // Salir cierra la sesión real.
      await tester.tap(find.text('Salir'));
      await _waitFor(tester, find.text('¡Hola! ¿Quién eres?'));
    } finally {
      if (studentId != null) {
        if (activityId != null) {
          try {
            final cleanupApi = ApiClient();
            await cleanupApi.login(_adminUser, _adminPassword);
            await cleanupApi.deleteActivity(studentId, activityId);
          } catch (_) {}
        }
        await _deleteUserByUsername(username);
      }
    }
  });
}
