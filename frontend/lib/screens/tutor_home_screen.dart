import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../utils/class_utils.dart';
import 'plan_b_form_screen.dart' show PlanBFormArgs;
import 'student_accessibility_screen.dart';
import '../widgets/logout_button.dart';

/// Inicio del tutor (profesor o familiar): lista de sus alumnos (con acceso a
/// su agenda/tareas y, si es profesor, a sus opciones de accesibilidad y
/// personalización, HU-36), apartado de planes B y, si es profesor, apartado
/// con sus clases debajo.
/// Cada apartado va dentro de un recuadro con borde.
/// TODO: confirmar con el grupo el diseño definitivo de esta pantalla (no hay
/// prototipo; el aspecto sigue el de las pantallas de administración).
class TutorHomeScreen extends StatefulWidget {
  /// Crea la pantalla de inicio del tutor.
  const TutorHomeScreen({super.key});

  @override
  State<TutorHomeScreen> createState() => _TutorHomeScreenState();
}

class _TutorHomeScreenState extends State<TutorHomeScreen> {
  // region Estado

  // Alumnos del tutor, cargados de la API.
  List<AppUser> _students = [];

  // Clases del profesor con sus alumnos, cargadas de la API.
  List<SchoolClass> _classes = [];

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _error;

  // true mientras se piden las opciones de un alumno para editarlas (se
  // bloquean los botones "Opciones" para no abrir dos veces).
  bool _openingOptions = false;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    _load();
  }

  // endregion

  // region Carga de datos

  // Pide los alumnos a GET /alum y, si es profesor, sus clases a GET /class.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final session = context.read<Session>();
    final api = session.api;

    try {
      final data = await api.getStudents();
      final students = data.map(AppUser.fromJson).toList();

      final teacherClasses = <SchoolClass>[];
      if (session.isTeacher) {
        final rawClasses = await api.getClasses();
        for (final c in rawClasses) {
          final id = (c['id'] as num).toInt();
          final name = (c['nombre'] as String).trim();
          final rawMembers = await api.getClassStudents(id);
          final members =
              rawMembers
                  .map(
                    (m) => AppUser(
                      id: m['id'] as String,
                      username: m['username'] as String,
                      role: UserRole.student,
                      classes: [name],
                    ),
                  )
                  .toList()
                ..sort(
                  (a, b) => a.username.toLowerCase().compareTo(
                    b.username.toLowerCase(),
                  ),
                );
          teacherClasses.add(SchoolClass(name, members, id: id));
        }
        teacherClasses.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      }

      if (!mounted) return;
      setState(() {
        _students = students;
        _classes = teacherClasses;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Abre el formulario de alta de alumnos (HU-59). Si se creó la cuenta,
  // el formulario devuelve true y se avisa de que falta la asignación.
  Future<void> _addStudent() async {
    final created = await context.push<bool>('/tutor/users/new');
    if (created == true && mounted) {
      _load();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: Colors.green.shade700,
            duration: const Duration(seconds: 6),
            content: Semantics(
              liveRegion: true,
              child: const Row(
                children: [
                  Icon(Icons.check_circle_outline, color: Colors.white),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Alumno creado correctamente. Se te ha asignado automáticamente',
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    }
  }

  // Abre el formulario de alta de planes B. Si se creó, el formulario
  // devuelve true y se avisa con un mensaje.
  Future<void> _addPlanB() async {
    final created = await context.push<bool>(
      '/tutor/planb/form',
      extra: const PlanBFormArgs(),
    );
    if (created == true && mounted) {
      _showMessage('Plan B creado correctamente.');
    }
  }

  // Edita las opciones de un alumno (HU-36). Pide sus datos a GET /users/{id}
  // (la API lo permite a un tutor del alumno) y abre la pantalla de
  // accesibilidad con los valores actuales. Al confirmar en la de
  // personalización, se guardan todas las opciones a la vez.
  Future<void> _editOptions(AppUser student) async {
    final session = context.read<Session>();
    final api = session.api;

    setState(() => _openingOptions = true);

    final Map<String, dynamic> data;
    try {
      data = await api.getUser(student.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _openingOptions = false);
      _showMessage(e.message, error: true);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
      return;
    }

    if (!mounted) return;
    setState(() => _openingOptions = false);

    final accessibility = data['opciones_accesibilidad'];

    final saved = await context.push<bool>(
      '/tutor/students/${student.id}/accessibility',
      extra: AccessibilityArgs(
        username: student.username,
        confirmLabel: 'Guardar cambios',
        // Se ven las opciones guardadas; las que el alumno aún no tenga
        // salen en "Vacío" para que las elija.
        initialValues: accessibilityFromApi(
          accessibility is Map<String, dynamic> ? accessibility : null,
        ),
        initialPersonalization: personalizationFromApi(data),
        // Si falla, la ApiException la muestra la pantalla de personalización.
        onConfirm: (options) =>
            api.updateUser(student.id, accessibilityOptions: options),
      ),
    );

    if (saved == true && mounted) {
      _showMessage('Opciones guardadas correctamente.');
    }
  }

  // Aviso en la parte de abajo de la pantalla (verde = bien, rojo = error).
  void _showMessage(String message, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
          duration: const Duration(seconds: 6),
          content: Semantics(
            liveRegion: true,
            child: Row(
              children: [
                Icon(
                  error ? Icons.error_outline : Icons.check_circle_outline,
                  color: Colors.white,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(message)),
              ],
            ),
          ),
        ),
      );
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inicio'),
        // Mismo estilo que la barra del listado de usuarios: color fijo y
        // sin cambio al hacer scroll.
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        actions: [AppLogoutButton(onPressed: session.logout)],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: _buildContent(session, text),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(Session session, TextTheme text) {
    final theme = Theme.of(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(_error!, style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _load, child: const Text('Reintentar')),
          ],
        ),
      );
    }

    final canEditOptions = session.isTeacher;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
      children: [
        Semantics(
          header: true,
          child: Text(
            'Hola, ${session.displayName}',
            style: text.headlineMedium,
          ),
        ),
        const SizedBox(height: 24),

        // region Sección Alumnos
        _SectionBox(
          children: [
            // Wrap en vez de Row: si en pantallas estrechas no caben el
            // título y el botón en la misma línea, el botón baja a la
            // siguiente en lugar de aplastar el título.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                const _SectionTitle(icon: Icons.school, label: 'Tus alumnos'),
                // Solo los profesores pueden crear cuentas de alumnos
                // (HU-59).
                if (session.isTeacher)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 56),
                    ),
                    onPressed: _addStudent,
                    icon: const Icon(Icons.person_add),
                    label: const Text('Añadir alumno'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_students.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: _EmptyMessage('Todavía no tienes alumnos asignados.'),
              )
            else
              for (final student in _students)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _StudentCard(
                    student: student,
                    onOptions: canEditOptions && !_openingOptions
                        ? () => _editOptions(student)
                        : null,
                    showOptions: canEditOptions,
                  ),
                ),
          ],
        ),
        // endregion

        // region Sección Planes B (profesores y familiares)
        const SizedBox(height: 24),
        _SectionBox(
          children: [
            const _SectionTitle(
              icon: Icons.lightbulb_outline,
              label: 'Planes B',
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 56),
                    ),
                    onPressed: _addPlanB,
                    icon: const Icon(Icons.add),
                    label: const Text('Añadir plan B'),
                  ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 56),
                    ),
                    onPressed: () => context.push('/tutor/planb'),
                    icon: const Icon(Icons.list_alt),
                    label: const Text('Mis planes B'),
                  ),
                ],
              ),
            ),
          ],
        ),
        // endregion

        // region Sección Clases (solo profesores)
        if (session.isTeacher) ...[
          const SizedBox(height: 24),
          _SectionBox(
            children: [
              const _SectionTitle(icon: Icons.groups, label: 'Tus clases'),
              const SizedBox(height: 16),
              if (_classes.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: _EmptyMessage('Todavía no tienes clases asignadas.'),
                )
              else
                for (final schoolClass in _classes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _TeacherClassCard(
                      schoolClass: schoolClass,
                      onTap: () => context.go(
                        '/tutor/classes/detail',
                        extra: schoolClass,
                      ),
                    ),
                  ),
            ],
          ),
        ],
        // endregion
      ],
    );
  }

  // endregion
}

// region Piezas visuales comunes

// Recuadro con borde que agrupa una sección (alumnos, planes B o clases).
// El relleno de abajo es menor porque cada tarjeta de dentro ya deja 12 px
// de separación por debajo.
class _SectionBox extends StatelessWidget {
  final List<Widget> children;
  const _SectionBox({required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant, width: 2),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

// Título de sección: icono + texto, anunciado como cabecera.
// El Row ocupa solo lo que necesita (min) para convivir con otros widgets
// dentro de un Wrap.
class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String label;
  const _SectionTitle({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      header: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: scheme.primary),
          const SizedBox(width: 12),
          Flexible(
            child: Text(label, style: Theme.of(context).textTheme.titleLarge),
          ),
        ],
      ),
    );
  }
}

// Cuadro pastel con un icono dentro (hace de "foto" de la tarjeta).
class _AvatarIcon extends StatelessWidget {
  final IconData icon;
  final Color background;
  final Color foreground;
  const _AvatarIcon({
    required this.icon,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(icon, size: 32, color: foreground),
    );
  }
}

// Mensaje cuando una lista está vacía, dentro de una tarjeta suave.
class _EmptyMessage extends StatelessWidget {
  final String message;
  const _EmptyMessage(this.message);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(message, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

// endregion

// region Tarjeta de alumno

// Una tarjeta de la lista: arriba, icono y datos del alumno; debajo, los
// botones "Opciones" (solo profesores), "Agenda" y "Tareas".
class _StudentCard extends StatelessWidget {
  final AppUser student;

  // Si se ve el botón "Opciones" (solo para profesores).
  final bool showOptions;

  // Qué hacer al pulsar "Opciones". Si es null, el botón se ve desactivado.
  final VoidCallback? onOptions;

  const _StudentCard({
    required this.student,
    this.showOptions = false,
    this.onOptions,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    // Botones grandes (mínimo 56 px de alto).
    final buttonStyle = FilledButton.styleFrom(minimumSize: const Size(0, 56));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        // Pastel y sin contorno, igual que las tarjetas del listado de usuarios.
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // region Datos del alumno
          Row(
            children: [
              _AvatarIcon(
                icon: Icons.person,
                background: scheme.primaryContainer,
                foreground: scheme.onPrimaryContainer,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Alumno: ${student.username}',
                      style: text.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      student.classes.isEmpty
                          ? 'Clases: ninguna'
                          : 'Clases: ${student.classes.join(', ')}',
                      style: text.bodyLarge,
                    ),
                  ],
                ),
              ),
            ],
          ),
          // endregion

          const SizedBox(height: 16),

          // region Botones (pasan a otra línea si no caben)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // Opciones de accesibilidad y personalización del alumno
              // (HU-36).
              if (showOptions)
                FilledButton.tonalIcon(
                  style: buttonStyle,
                  onPressed: onOptions,
                  icon: const Icon(Icons.tune),
                  label: const Text('Opciones'),
                ),
              // Abre la agenda del alumno (el nombre viaja en `extra`).
              FilledButton.tonalIcon(
                style: buttonStyle,
                onPressed: () => context.go(
                  '/tutor/students/${student.id}/agenda',
                  extra: student.username,
                ),
                icon: const Icon(Icons.calendar_month),
                label: const Text('Agenda'),
              ),
              // Abre las tareas del alumno (el nombre viaja en `extra`).
              FilledButton.tonalIcon(
                style: buttonStyle,
                onPressed: () => context.go(
                  '/tutor/students/${student.id}/activities',
                  extra: student.username,
                ),
                icon: const Icon(Icons.checklist),
                label: const Text('Tareas'),
              ),
            ],
          ),
          // endregion
        ],
      ),
    );
  }
}

// endregion

// region Tarjeta de clase del profesor

class _TeacherClassCard extends StatelessWidget {
  final SchoolClass schoolClass;
  final VoidCallback onTap;

  const _TeacherClassCard({required this.schoolClass, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final count = schoolClass.students.length;
    final subtitle = count == 1 ? '1 alumno' : '$count alumnos';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer.withAlpha(130),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            _AvatarIcon(
              icon: Icons.groups,
              background: scheme.secondaryContainer,
              foreground: scheme.onSecondaryContainer,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Clase: ${schoolClass.name}', style: text.titleMedium),
                  const SizedBox(height: 4),
                  Text(subtitle, style: text.bodyMedium),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.chevron_right, size: 32, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

// endregion
