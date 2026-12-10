import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../state/session.dart';

// Marco de las pantallas del alumno: una barra superior con "Salir", la
// pantalla de cada pestaña (`child`) y, debajo, una barra fija con los
// apartados activos según su configuración:
//  - Inicio (/home): sus próximas actividades / recordatorios (si está activo).
//  - Hoy (/agenda): el día de hoy por franjas.
//  - Semana (/week): un día cada vez, de lunes a domingo.
//  - Completadas (/activities/completed): tareas ya hechas.
// Lo monta el router (ShellRoute). Cada pestaña es una ruta, así que al
// cambiar de pestaña la pantalla se vuelve a crear y recarga sus datos.
// Pantallas como el formulario de actividades se abren por encima de la
// barra (fuera de este marco).
class StudentShell extends StatelessWidget {
  // Ruta actual (sin parámetros), para saber qué pestaña está marcada.
  final String path;

  // Pantalla de la pestaña activa.
  final Widget child;

  const StudentShell({super.key, required this.path, required this.child});

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final showHome = session.reminders;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final items = <({String route, NavigationDestination destination})>[
      if (showHome)
        (
        route: '/home',
        destination: const NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: 'Inicio',
        ),
        ),
      (
      route: '/agenda',
      destination: const NavigationDestination(
        icon: Icon(Icons.today_outlined),
        selectedIcon: Icon(Icons.today),
        label: 'Hoy',
      ),
      ),
      (
      route: '/week',
      destination: const NavigationDestination(
        icon: Icon(Icons.calendar_view_week_outlined),
        selectedIcon: Icon(Icons.calendar_view_week),
        label: 'Semana',
      ),
      ),
      (
      route: '/activities/completed',
      destination: const NavigationDestination(
        icon: Icon(Icons.check_circle_outline),
        selectedIcon: Icon(Icons.check_circle),
        label: 'Completadas',
      ),
      ),
    ];

    int selectedIndex = items.indexWhere((item) => path.startsWith(item.route));
    if (selectedIndex < 0) selectedIndex = 0;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: context.read<Session>().logout,
            child: const Text('Salir'),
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