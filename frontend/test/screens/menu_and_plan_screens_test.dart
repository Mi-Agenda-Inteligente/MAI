import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mai/api/api_client.dart';
import 'package:mai/models/plan_b.dart';
import 'package:mai/screens/menu_types_screen.dart';
import 'package:mai/screens/plan_b_form_screen.dart';
import 'package:mai/screens/plan_b_screen.dart';
import 'package:mai/screens/plan_b_view_screen.dart';
import 'package:mai/state/session.dart';

import '../helpers/fakes.dart';

Future<Session> _adminSession(FakeApiClient api) => loggedSession(
      api,
      user: userJson(id: 'a1', username: 'admin', role: 'Admin'),
    );

GoRouter _router(String initial, List<RouteBase> routes) =>
    GoRouter(initialLocation: initial, routes: routes);

void main() {
  group('MenuTypesScreen', () {
    testWidgets('carga y muestra los tipos de menú', (tester) async {
      final api = FakeApiClient()..menuTypes = ['basica', 'hiposodica'];
      final session = await _adminSession(api);

      await pumpWithProviders(
        tester,
        const MenuTypesScreen(),
        session: session,
      );
      await tester.pumpAndSettle();

      expect(find.text('Gestión de menús'), findsOneWidget);
      expect(find.text('basica'), findsOneWidget);
      expect(find.text('hiposodica'), findsOneWidget);
    });

    testWidgets('muestra aviso si no hay tipos de menú', (tester) async {
      final session = await _adminSession(FakeApiClient());

      await pumpWithProviders(
        tester,
        const MenuTypesScreen(),
        session: session,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Todavía no hay tipos de menú configurados.'),
        findsOneWidget,
      );
    });

    testWidgets('añade un tipo de menú y recarga la lista', (tester) async {
      final api = FakeApiClient();
      final session = await _adminSession(api);

      await pumpWithProviders(
        tester,
        const MenuTypesScreen(),
        session: session,
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'sin gluten');
      await tester.tap(find.widgetWithText(FilledButton, 'Añadir'));
      await tester.pumpAndSettle();

      expect(api.createdMenuTypes, ['sin gluten']);
      expect(find.text('sin gluten'), findsOneWidget);
      expect(
        find.text('Tipo de menú "sin gluten" añadido.'),
        findsOneWidget,
      );
    });

    testWidgets('edita un tipo de menú existente', (tester) async {
      final api = FakeApiClient()..menuTypes = ['basica'];
      final session = await _adminSession(api);

      await pumpWithProviders(
        tester,
        const MenuTypesScreen(),
        session: session,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Editar "basica"'));
      await tester.pumpAndSettle();
      expect(find.text('Editar tipo de menú'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'blanda');
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();

      expect(api.renamedMenuTypes, [
        {'oldId': 'basica', 'newId': 'blanda'},
      ]);
      expect(find.text('blanda'), findsOneWidget);
      expect(find.text('basica'), findsNothing);
    });

    testWidgets('elimina un tipo de menú tras confirmar', (tester) async {
      final api = FakeApiClient()..menuTypes = ['triturada'];
      final session = await _adminSession(api);

      await pumpWithProviders(
        tester,
        const MenuTypesScreen(),
        session: session,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Eliminar "triturada"'));
      await tester.pumpAndSettle();
      expect(find.text('Eliminar tipo de menú'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();

      expect(api.deletedMenuTypes, ['triturada']);
      expect(find.text('triturada'), findsNothing);
      expect(
        find.text('Todavía no hay tipos de menú configurados.'),
        findsOneWidget,
      );
    });

    testWidgets('cancelar el borrado no elimina nada', (tester) async {
      final api = FakeApiClient()..menuTypes = ['triturada'];
      final session = await _adminSession(api);

      await pumpWithProviders(
        tester,
        const MenuTypesScreen(),
        session: session,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Eliminar "triturada"'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(api.deletedMenuTypes, isEmpty);
      expect(find.text('triturada'), findsOneWidget);
    });

    testWidgets('muestra el error y permite reintentar', (tester) async {
      final api = FakeApiClient()
        ..errors['getMenuTypes'] = ApiException('Fallo al cargar', statusCode: 500);
      final session = await _adminSession(api);

      await pumpWithProviders(
        tester,
        const MenuTypesScreen(),
        session: session,
      );
      await tester.pumpAndSettle();

      expect(find.text('Fallo al cargar'), findsOneWidget);

      api.errors.remove('getMenuTypes');
      api.menuTypes = ['basica'];
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('basica'), findsOneWidget);
    });
  });

  group('PlanBScreen', () {
    GoRouter planBRouter({PlanB? initialPlan}) => _router('/tutor/planb', [
          GoRoute(
            path: '/tutor/planb',
            builder: (_, _) => const PlanBScreen(),
            routes: [
              GoRoute(
                path: 'form',
                builder: (_, state) => PlanBFormScreen(
                  plan: (state.extra as PlanBFormArgs?)?.plan,
                ),
              ),
            ],
          ),
        ]);

    testWidgets('lista los planes ordenados y permite añadir uno',
        (tester) async {
      final api = FakeApiClient()
        ..plans = [
          {'id': 1, 'nombre': 'Zambullida', 'descripcion': 'Agua'},
          {'id': 2, 'nombre': 'Abrazo', 'descripcion': 'Cariño'},
        ];
      final session = await _adminSession(api);
      final router = planBRouter();

      await pumpRouterWithProviders(tester, router, session: session);
      await tester.pumpAndSettle();

      expect(find.text('Tus planes B'), findsOneWidget);
      expect(find.text('Abrazo'), findsOneWidget);
      expect(find.text('Zambullida'), findsOneWidget);

      await tester.tap(find.text('Añadir plan B'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo plan B'), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Plan calma');
      await tester.enterText(fields.at(1), 'Respirar');
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();

      expect(api.createdPlans, [
        {
          'nombre': 'Plan calma',
          'descripcion': 'Respirar',
          'pictogramas': <int>[],
        },
      ]);
      expect(find.text('Plan calma'), findsOneWidget);
      expect(find.text('Plan B creado.'), findsOneWidget);
    });

    testWidgets('muestra estado vacío', (tester) async {
      final session = await _adminSession(FakeApiClient());
      await pumpRouterWithProviders(tester, planBRouter(), session: session);
      await tester.pumpAndSettle();

      expect(
        find.text('Todavía no has creado ningún plan B.'),
        findsOneWidget,
      );
    });

    testWidgets('editar un plan y eliminar otro', (tester) async {
      final api = FakeApiClient()
        ..plans = [
          {'id': 1, 'nombre': 'Plan uno', 'descripcion': 'Desc uno'},
          {'id': 2, 'nombre': 'Plan dos', 'descripcion': 'Desc dos'},
        ];
      final session = await _adminSession(api);
      await pumpRouterWithProviders(tester, planBRouter(), session: session);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Editar Plan uno'));
      await tester.pumpAndSettle();
      expect(find.text('Editar plan B'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'Plan editado');
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();

      expect(api.updatedPlans.single['id'], 1);
      expect(api.updatedPlans.single['nombre'], 'Plan editado');
      expect(find.text('Plan editado'), findsOneWidget);
      expect(find.text('Plan B guardado.'), findsOneWidget);

      await tester.tap(find.byTooltip('Eliminar Plan dos'));
      await tester.pumpAndSettle();
      expect(find.text('Eliminar plan B'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();

      expect(api.deletedPlans, [2]);
      expect(find.text('Plan dos'), findsNothing);
      expect(find.text('Plan B eliminado.'), findsOneWidget);
    });

    testWidgets('muestra error de carga', (tester) async {
      final api = FakeApiClient()
        ..errors['getPlansB'] = ApiException('Sin planes', statusCode: 500);
      final session = await _adminSession(api);
      await pumpRouterWithProviders(tester, planBRouter(), session: session);
      await tester.pumpAndSettle();

      expect(find.text('Sin planes'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });
  });

  group('PlanBFormScreen', () {
    GoRouter formRouter() => _router('/tutor/planb/form', [
          GoRoute(
            path: '/tutor/planb',
            builder: (_, _) => const Scaffold(body: Text('lista planes')),
            routes: [
              GoRoute(
                path: 'form',
                builder: (_, _) => const PlanBFormScreen(),
              ),
            ],
          ),
        ]);

    testWidgets('valida el nombre obligatorio', (tester) async {
      final session = await _adminSession(FakeApiClient());
      await pumpRouterWithProviders(tester, formRouter(), session: session);

      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();

      expect(find.text('Ponle un nombre al plan B.'), findsOneWidget);
    });

    testWidgets('muestra error de la API al guardar', (tester) async {
      final api = FakeApiClient()
        ..errors['createPlanB'] =
            ApiException('Nombre repetido', statusCode: 409);
      final session = await _adminSession(api);
      await pumpRouterWithProviders(tester, formRouter(), session: session);

      await tester.enterText(find.byType(TextField).at(0), 'Plan');
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();

      expect(find.text('Nombre repetido'), findsOneWidget);
    });

    testWidgets('cancelar vuelve a la pantalla anterior', (tester) async {
      final session = await _adminSession(FakeApiClient());
      await pumpRouterWithProviders(tester, formRouter(), session: session);

      await tester.tap(find.widgetWithText(TextButton, 'Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('lista planes'), findsOneWidget);
    });
  });

  group('PlanBViewScreen', () {
    GoRouter viewRouter(int id) => _router('/activities/planb/$id', [
          GoRoute(
            path: '/activities',
            builder: (_, _) => const Scaffold(body: Text('lista actividades')),
            routes: [
              GoRoute(
                path: 'planb/:id',
                builder: (_, state) => PlanBViewScreen(
                  planId: int.parse(state.pathParameters['id']!),
                ),
              ),
            ],
          ),
        ]);

    testWidgets('muestra nombre y descripción del plan', (tester) async {
      final api = FakeApiClient()
        ..plansById[7] = {
          'id': 7,
          'nombre': 'Plan relax',
          'descripcion': 'Ir al patio',
          'pictogramas': <int>[],
        };
      final session = await loggedSession(
        api,
        user: userJson(id: 's1', username: 'ana', role: 'Alumno'),
      );

      await pumpRouterWithProviders(
        tester,
        viewRouter(7),
        session: session,
      );
      await tester.pumpAndSettle();

      expect(find.text('Plan relax'), findsOneWidget);
      expect(find.text('Ir al patio'), findsOneWidget);

      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('lista actividades'), findsOneWidget);
    });

    testWidgets('muestra error si no encuentra el plan y permite reintentar',
        (tester) async {
      final api = FakeApiClient();
      final session = await loggedSession(
        api,
        user: userJson(id: 's1', username: 'ana', role: 'Alumno'),
      );

      await pumpRouterWithProviders(
        tester,
        viewRouter(99),
        session: session,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No se ha encontrado lo que buscas.'),
        findsOneWidget,
      );

      api.plansById[99] = {
        'id': 99,
        'nombre': 'Plan recuperado',
        'descripcion': '',
        'pictogramas': <int>[],
      };
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('Plan recuperado'), findsOneWidget);
    });

    testWidgets('con pictogramas activados los muestra', (tester) async {
      final api = FakeApiClient()
        ..plansById[7] = {
          'id': 7,
          'nombre': 'Plan con dibujos',
          'descripcion': 'Desc',
          'pictogramas': [7114],
        };
      final session = await loggedSession(
        api,
        user: userJson(id: 's1', username: 'ana', role: 'Alumno'),
      );

      await pumpRouterWithProviders(
        tester,
        viewRouter(7),
        session: session,
      );
      await tester.pumpAndSettle();

      expect(find.text('Plan con dibujos'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
    });
  });
}
