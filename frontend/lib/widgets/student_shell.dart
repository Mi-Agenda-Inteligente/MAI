import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../state/session.dart';
import '../widgets/task_pictos.dart';
import '../widgets/ui_pictos.dart';
import '../widgets/logout_button.dart';

/// Marco de las pantallas del alumno: una barra superior con "Salir", la
/// pantalla de cada pestaña (`child`) y, debajo, una barra fija con los
/// apartados activos según su configuración:
///  - Inicio (/home): sus próximas actividades / recordatorios (si está activo).
///  - Hoy (/agenda): el día de hoy por franjas.
///  - Semana (/week): un día cada vez, de lunes a domingo.
///  - Completadas (/activities/completed): tareas ya hechas.
///  - Ajustes (/settings): su personalización (solo si tiene la independencia
///    en "Avanzado").
/// Si el alumno tiene pictogramas activados, cada apartado lleva su pictograma
/// (ver widgets/ui_pictos.dart) en lugar del icono, siempre con el texto debajo.
/// Lo monta el router (ShellRoute). Cada pestaña es una ruta, así que al
/// cambiar de pestaña la pantalla se vuelve a crear y recarga sus datos.
/// Pantallas como el formulario de actividades se abren por encima de la
/// barra (fuera de este marco).
class StudentShell extends StatelessWidget {
  /// Ruta actual (sin parámetros), para saber qué pestaña está marcada.
  final String path;

  /// Pantalla de la pestaña activa.
  final Widget child;

  /// Crea el marco de navegación del alumno para la ruta y el contenido indicados.
  const StudentShell({super.key, required this.path, required this.child});

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final showHome = session.reminders;
    final pictos = session.showPictograms;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    // Icono de una pestaña: su pictograma si el alumno los tiene activados y,
    // si no, el icono de siempre.
    Widget icon(TaskPicto picto, IconData fallback) =>
        pictos ? TaskPictoImage(picto, size: 36) : Icon(fallback);

    final items = <({String route, NavigationDestination destination})>[
      if (showHome)
        (
          route: '/home',
          destination: NavigationDestination(
            icon: icon(UiPictos.home, Icons.home_outlined),
            selectedIcon: icon(UiPictos.home, Icons.home),
            label: 'Inicio',
          ),
        ),
      (
        route: '/agenda',
        destination: NavigationDestination(
          icon: icon(UiPictos.today, Icons.today_outlined),
          selectedIcon: icon(UiPictos.today, Icons.today),
          label: 'Hoy',
        ),
      ),
      (
        route: '/week',
        destination: NavigationDestination(
          icon: icon(UiPictos.week, Icons.calendar_view_week_outlined),
          selectedIcon: icon(UiPictos.week, Icons.calendar_view_week),
          label: 'Semana',
        ),
      ),
      (
        route: '/activities/completed',
        destination: NavigationDestination(
          icon: icon(UiPictos.completed, Icons.check_circle_outline),
          selectedIcon: icon(UiPictos.completed, Icons.check_circle),
          label: 'Completadas',
        ),
      ),
      // Solo los alumnos con independencia "Avanzado" cambian su personalización.
      if (session.isCapable)
        (
          route: '/settings',
          destination: NavigationDestination(
            icon: icon(UiPictos.settings, Icons.settings_outlined),
            selectedIcon: icon(UiPictos.settings, Icons.settings),
            label: 'Ajustes',
          ),
        ),
    ];

    int selectedIndex = items.indexWhere((item) => path.startsWith(item.route));
    if (selectedIndex < 0) selectedIndex = 0;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          AppLogoutButton(
            onPressed: context.read<Session>().logout,
            showPicto: true,
          ),
        ],
      ),
      body: child,
      // Barra grande y con texto siempre visible: nunca solo iconos.
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarTheme.of(context).copyWith(
          height: 88,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => text.labelSmall?.copyWith(
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w800
                  : FontWeight.w500,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              size: 36,
              color: states.contains(WidgetState.selected)
                  ? scheme.onSecondaryContainer
                  : scheme.onSurfaceVariant,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) => context.go(items[i].route),
          destinations: [for (final item in items) item.destination],
        ),
      ),
    );
  }

  // endregion
}
