import 'dart:ui' show SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mai/state/session.dart';
import 'package:mai/widgets/back_button.dart';
import 'package:mai/widgets/complete_activity_dialogs.dart';
import 'package:mai/widgets/discard_activity_dialogs.dart';
import 'package:mai/widgets/logout_button.dart';
import 'package:mai/widgets/mascot.dart';
import 'package:mai/widgets/student_shell.dart';
import 'package:mai/widgets/task_pictos.dart';
import 'package:mai/widgets/ui_pictos.dart';
import 'package:provider/provider.dart';

import '../helpers/fakes.dart';

void main() {
  testWidgets('AppBackButton muestra flecha, texto y pictograma si procede',
      (tester) async {
    final session = Session(FakeApiClient());
    var pressed = 0;

    await pumpWithProviders(
      tester,
      Scaffold(
        appBar: AppBar(
          leadingWidth: AppBackButton.width,
          leading: AppBackButton(onPressed: () => pressed++),
        ),
      ),
      session: session,
    );

    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    expect(find.text('Volver'), findsOneWidget);
    // Sin sesión showPictograms es true: el botón incluye pictograma.
    expect(find.byType(TaskPictoImage), findsOneWidget);

    await tester.tap(find.text('Volver'));
    expect(pressed, 1);
  });

  testWidgets('AppBackButton deshabilitado y en modo solo icono',
      (tester) async {
    await pumpWithProviders(
      tester,
      const Scaffold(
        body: Row(
          children: [
            AppBackButton(onPressed: null),
            AppBackButton(onPressed: null, showLabel: false),
          ],
        ),
      ),
    );

    expect(find.byTooltip('Volver'), findsOneWidget);
    expect(find.text('Volver'), findsOneWidget);
    final buttons = tester.widgetList<ButtonStyleButton>(
      find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(buttons.every((b) => b.onPressed == null), isTrue);
  });

  testWidgets('AppLogoutButton muestra texto y pictograma con opción activa',
      (tester) async {
    final api = FakeApiClient();
    final session = await loggedSession(
      api,
      user: userJson(id: 's1', username: 'ana', role: 'Alumno'),
    );
    await pumpWithProviders(
      tester,
      Scaffold(
        appBar: AppBar(
          actions: [
            AppLogoutButton(onPressed: () {}, showPicto: true),
          ],
        ),
      ),
      session: session,
    );
    await tester.pump();

    expect(find.text('Salir'), findsOneWidget);
    expect(find.byIcon(Icons.logout_rounded), findsOneWidget);
    // El alumno tiene pictogramas activados por defecto (aunque la imagen
    // de ARASAAC no cargue en test, el widget del pictograma está montado).
    expect(find.byType(TaskPictoImage), findsOneWidget);
  });

  testWidgets('StudentShell muestra las pestañas según recordatorios y rol',
      (tester) async {
    final api = FakeApiClient();
    final session = await loggedSession(
      api,
      user: userJson(
        id: 's1',
        username: 'ana',
        role: 'Alumno',
        accessibility: {'alumno_pictogramas': false},
      ),
    );

    await pumpWithProviders(
      tester,
      const StudentShell(
        path: '/agenda',
        child: Text('contenido de agenda'),
      ),
      session: session,
    );

    expect(find.text('contenido de agenda'), findsOneWidget);
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Semana'), findsOneWidget);
    expect(find.text('Completadas'), findsOneWidget);
    // Sin pictogramas activados se usan los iconos Material.
    expect(find.byIcon(Icons.today), findsOneWidget);
  });

  testWidgets('StudentShell oculta Inicio si no hay recordatorios',
      (tester) async {
    final api = FakeApiClient();
    final session = await loggedSession(
      api,
      user: userJson(
        id: 's1',
        username: 'ana',
        role: 'Alumno',
        accessibility: {'alumno_pictogramas': false},
        personalization: {'recordatorio': false},
      ),
    );

    await pumpWithProviders(
      tester,
      const StudentShell(
        path: '/week',
        child: SizedBox.shrink(),
      ),
      session: session,
    );

    expect(find.text('Inicio'), findsNothing);
    expect(find.text('Semana'), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Completadas'), findsOneWidget);
  });

  testWidgets('PictoLabel con pictogramas muestra imagen y texto',
      (tester) async {
    final api = FakeApiClient();
    final session = await loggedSession(
      api,
      user: userJson(id: 's1', username: 'ana', role: 'Alumno'),
    );
    const picto = TaskPicto('Prueba', id: 1);

    await pumpWithProviders(
      tester,
      const Scaffold(
        body: Column(
          children: [
            PictoLabel(picto: picto, text: 'Etiqueta'),
            PictoLabel(
              picto: picto,
              text: 'Solo texto',
              direction: Axis.vertical,
              showPictos: false,
            ),
            PictoLabel(
              picto: picto,
              text: 'Oculto',
              showText: false,
            ),
          ],
        ),
      ),
      session: session,
    );
    await tester.pump();

    expect(find.text('Etiqueta'), findsOneWidget);
    expect(find.text('Solo texto'), findsOneWidget);
    // Oculto: el texto no se dibuja, pero sigue en Semantics.
    expect(find.text('Oculto'), findsNothing);
    expect(find.byType(TaskPictoImage), findsNWidgets(2));
  });

  testWidgets('PictoLabel sin pictogramas siempre muestra el texto',
      (tester) async {
    final api = FakeApiClient();
    final session = await loggedSession(
      api,
      user: userJson(
        id: 's1',
        username: 'ana',
        role: 'Alumno',
        accessibility: {'alumno_pictogramas': false},
      ),
    );

    await pumpWithProviders(
      tester,
      const Scaffold(
        body: PictoLabel(
          picto: TaskPicto('Prueba', id: 1),
          text: 'Visible igualmente',
          showText: false,
        ),
      ),
      session: session,
    );

    expect(find.text('Visible igualmente'), findsOneWidget);
    expect(find.byType(TaskPictoImage), findsNothing);
  });

  testWidgets('Pet con menos estímulos no reproduce animación ni responde',
      (tester) async {
    final api = FakeApiClient();
    final session = await loggedSession(
      api,
      user: userJson(id: 's1', username: 'ana', role: 'Alumno'),
    );

    await tester.runAsync(() async {
      await pumpWithProviders(
        tester,
        const Scaffold(body: Center(child: Pet(lessStimuli: true, size: 80))),
        session: session,
      );
      // Da tiempo a que cargue el asset y decodifique la imagen.
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    final semantics = tester.getSemantics(find.byType(Pet));
    expect(semantics.label, 'Mascota');
    expect(
      tester.widget<RawImage>(find.byType(RawImage)).image,
      isNotNull,
    );
    expect(semantics.hasFlag(SemanticsFlag.isButton), isFalse);
  });

  testWidgets('CompletedBadge muestra el aviso verde accesible',
      (tester) async {
    await pumpWithProviders(
      tester,
      const Scaffold(body: Center(child: CompletedBadge())),
    );

    expect(find.text('Tareas completadas'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    final semantics = tester.getSemantics(find.byType(CompletedBadge));
    expect(semantics.label, 'Tareas completadas');
  });

  testWidgets('askStudentToComplete devuelve true al confirmar', (tester) async {
    bool? result;
    await pumpWithProviders(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await askStudentToComplete(context);
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('¿Has terminado esta tarea?'), findsOneWidget);

    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('askStudentToComplete devuelve false al volver', (tester) async {
    bool? result;
    await pumpWithProviders(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await askStudentToComplete(context);
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('showCelebration muestra el mensaje y se cierra al tocar',
      (tester) async {
    await pumpWithProviders(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showCelebration(context, confetti: false),
              child: const Text('Celebrar'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Celebrar'));
    await tester.pumpAndSettle();
    expect(find.text('¡Bien hecho!'), findsOneWidget);

    await tester.tap(find.text('¡Bien hecho!'));
    await tester.pumpAndSettle();
    expect(find.text('¡Bien hecho!'), findsNothing);
  });

  testWidgets('showCelebration se cierra solo a los 4 segundos',
      (tester) async {
    await pumpWithProviders(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showCelebration(context, confetti: true),
              child: const Text('Celebrar'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Celebrar'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('¡Bien hecho!'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('¡Bien hecho!'), findsNothing);
  });

  testWidgets('askStudentToDiscard requiere dos confirmaciones',
      (tester) async {
    bool? result;
    await pumpWithProviders(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await askStudentToDiscard(context);
              },
              child: const Text('Descartar tarea'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Descartar tarea'));
    await tester.pumpAndSettle();
    expect(find.text('¿Descartamos esta tarea?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Descartar'));
    await tester.pumpAndSettle();
    expect(find.text('Ok, vamos a quitarla.'), findsOneWidget);

    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('askStudentToDiscard devuelve false si se pulsa Volver',
      (tester) async {
    bool? result;
    await pumpWithProviders(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await askStudentToDiscard(context);
              },
              child: const Text('Descartar tarea'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Descartar tarea'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('los botones del shell tienen tooltips y el provider notifica',
      (tester) async {
    final session = Session(FakeApiClient());
    await pumpWithProviders(
      tester,
      const Scaffold(
        body: Center(
          child: AppBackButton(onPressed: null, showLabel: false),
        ),
      ),
      session: session,
    );

    expect(
      tester
          .widgetList<IconButton>(find.byType(IconButton))
          .any((b) => b.tooltip == 'Volver'),
      isTrue,
    );
    // El widget escucha a Session y se reconstruye sin errores.
    session.notifyListeners();
    await tester.pump();
    expect(find.byType(AppBackButton), findsOneWidget);
  });

  testWidgets('AppBackButton con pictogramas activados los muestra',
      (tester) async {
    final api = FakeApiClient();
    final session = await loggedSession(
      api,
      user: userJson(id: 's1', username: 'ana', role: 'Alumno'),
    );

    await pumpWithProviders(
      tester,
      Scaffold(
        appBar: AppBar(
          leadingWidth: AppBackButton.width,
          leading: AppBackButton(onPressed: () {}),
        ),
      ),
      session: session,
    );
    await tester.pump();

    expect(find.byType(TaskPictoImage), findsOneWidget);
  });

  testWidgets('StudentShell marca la pestaña activa según path',
      (tester) async {
    final api = FakeApiClient();
    final session = await loggedSession(
      api,
      user: userJson(
        id: 's1',
        username: 'ana',
        role: 'Alumno',
        accessibility: {'alumno_pictogramas': false},
      ),
    );

    await pumpWithProviders(
      tester,
      const StudentShell(
        path: '/activities/completed',
        child: Text('completadas'),
      ),
      session: session,
    );

    final selectedTab = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == 'Completadas',
      ),
    );
    expect(selectedTab.properties.selected, isTrue);
    expect(find.text('Completadas'), findsOneWidget);
    expect(
      Provider.of<Session>(tester.element(find.byType(StudentShell)),
          listen: false),
      same(session),
    );
  });
}
