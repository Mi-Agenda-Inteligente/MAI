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

    // Icono de una pestaña: su pictograma si el alumno los tiene activados y,
    // si no, el icono de siempre.
    Widget icon(TaskPicto picto, IconData fallback) =>
        pictos ? TaskPictoImage(picto, size: 36) : Icon(fallback);

    final items = <_NavItem>[
      if (showHome)
        _NavItem(
          route: '/home',
          label: 'Inicio',
          icon: icon(UiPictos.home, Icons.home_outlined),
          selectedIcon: icon(UiPictos.home, Icons.home),
        ),
      _NavItem(
        route: '/agenda',
        label: 'Hoy',
        icon: icon(UiPictos.today, Icons.today_outlined),
        selectedIcon: icon(UiPictos.today, Icons.today),
      ),
      _NavItem(
        route: '/week',
        label: 'Semana',
        icon: icon(UiPictos.week, Icons.calendar_view_week_outlined),
        selectedIcon: icon(UiPictos.week, Icons.calendar_view_week),
      ),
      _NavItem(
        route: '/activities/completed',
        label: 'Completadas',
        icon: icon(UiPictos.completed, Icons.check_circle_outline),
        selectedIcon: icon(UiPictos.completed, Icons.check_circle),
      ),
      // Solo los alumnos con independencia "Avanzado" cambian su personalización.
      if (session.isCapable)
        _NavItem(
          route: '/settings',
          label: 'Ajustes',
          icon: icon(UiPictos.settings, Icons.settings_outlined),
          selectedIcon: icon(UiPictos.settings, Icons.settings),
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
      bottomNavigationBar: _StudentNavBar(
        items: items,
        selectedIndex: selectedIndex,
        onSelected: (i) => context.go(items[i].route),
      ),
    );
  }

  // endregion
}

/// Un apartado de la barra inferior: su ruta, su texto y sus dos iconos.
class _NavItem {
  final String route;
  final String label;
  final Widget icon;
  final Widget selectedIcon;

  const _NavItem({
    required this.route,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}

/// Barra inferior del alumno: los apartados repartidos a partes iguales y
/// separados por líneas finas. Si un texto no cabe, se encoge en vez de pasar
/// a otra línea.
class _StudentNavBar extends StatelessWidget {
  final List<_NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const _StudentNavBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  static const _height = 88.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: scheme.surfaceContainer,
      elevation: 3,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: _height,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                // Línea fina entre un apartado y el siguiente.
                if (i > 0)
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    indent: 16,
                    endIndent: 16,
                    color: scheme.outlineVariant,
                  ),
                Expanded(
                  child: _NavButton(
                    item: items[i],
                    selected: i == selectedIndex,
                    onTap: () => onSelected(i),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Un apartado de la barra: icono (con fondo si está elegido) y texto debajo.
class _NavButton extends StatelessWidget {
  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color =
        selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          // Margen a los lados: el texto nunca llega a tocar las líneas.
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.secondaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: IconTheme(
                  data: IconThemeData(size: 36, color: color),
                  child: selected ? item.selectedIcon : item.icon,
                ),
              ),
              const SizedBox(height: 4),
              // Si el texto no cabe, se hace más pequeño en lugar de pasar a
              // una segunda línea.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  maxLines: 1,
                  softWrap: false,
                  style: text.labelSmall?.copyWith(
                    fontSize: 12,
                    color: color,
                    fontWeight:
                        selected ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}