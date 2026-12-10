// ╔══════════════════════════════════════════════════════════════════╗
// ║                                                                  ║
// ║               P R O V I S I O N A L                              ║
// ║                                                                  ║
// ║   Esta pantalla NO está prototipada ni diseñada.                 ║
// ║   Es solo un marcador de sitio para que el router tenga          ║
// ║   un destino válido cuando entra un tutor (profesor/familiar).   ║
// ║                                                                  ║
// ║   TODO: sustituir por el diseño real cuando el grupo lo defina   ║
// ║         y la API tenga un endpoint de "mis alumnos".             ║
// ║                                                                  ║
// ╚══════════════════════════════════════════════════════════════════╝

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../utils/class_utils.dart';
import 'student_accessibility_screen.dart';

// Inicio del tutor (profesor o familiar): lista de sus alumnos (con acceso a
// su agenda/tareas y, si es profesor, a sus opciones de accesibilidad y
// personalización, HU-36) y, si es profesor, apartado con sus clases debajo.
class TutorHomeScreen extends StatefulWidget {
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
          final members = rawMembers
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
                  (a, b) =>
                  a.username.toLowerCase().compareTo(b.username.toLowerCase()),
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
                  Icon(
                    Icons.check_circle_outline,
                    color: Colors.white,
                  ),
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
        actions: [
          // Cierra la sesión y el router vuelve al login.
          TextButton(onPressed: session.logout, child: const Text('Salir')),
        ],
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
        const SizedBox(height: 16),

        // --- Sección Alumnos ---
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Semantics(
              header: true,
              child: Text('Tus alumnos', style: text.titleLarge),
            ),
            // Solo los profesores pueden crear cuentas de alumnos (HU-59).
            if (session.isTeacher)
              FilledButton.icon(
                onPressed: _addStudent,
                icon: const Icon(Icons.person_add),
                label: const Text('Añadir alumno'),
              ),
          ],
        ),
        const SizedBox(height: 16),

        if (_students.isEmpty)
          Text(
            'Todavía no tienes alumnos asignados.',
            style: theme.textTheme.titleMedium,
          )
        else
          for (final student in _students) ...[
            _StudentCard(
              student: student,
              onOptions: canEditOptions && !_openingOptions
                  ? () => _editOptions(student)
                  : null,
              showOptions: canEditOptions,
            ),
            const SizedBox(height: 12),
          ],

        // --- Sección Clases (solo profesores) ---
        if (session.isTeacher) ...[
          const SizedBox(height: 32),
          Semantics(
            header: true,
            child: Text('Tus clases', style: text.titleLarge),
          ),
          const SizedBox(height: 16),
          if (_classes.isEmpty)
            Text(
              'Todavía no tienes clases asignadas.',
              style: theme.textTheme.titleMedium,
            )
          else
            for (final schoolClass in _classes) ...[
              _TeacherClassCard(
                schoolClass: schoolClass,
                onTap: () => context.go(
                  '/tutor/classes/detail',
                  extra: schoolClass,
                ),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ],
    );
  }

// endregion
}

// region Tarjeta de alumno

// Una tarjeta de la lista: datos a la izquierda y los botones "Opciones" (solo
// profesores) y "Agenda" / "Tareas" a la derecha.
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

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        // Pastel y sin contorno, igual que las tarjetas del listado de usuarios.
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Alumno: ${student.username}', style: text.titleMedium),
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
          const SizedBox(width: 12),
          // Opciones de accesibilidad y personalización del alumno (HU-36).
          if (showOptions) ...[
            TextButton(onPressed: onOptions, child: const Text('Opciones')),
            const SizedBox(width: 8),
          ],
          // Abre la agenda del alumno (el nombre viaja en `extra`).
          FilledButton.tonal(
            onPressed: () => context.go(
              '/tutor/students/${student.id}/agenda',
              extra: student.username,
            ),
            child: const Text('Agenda'),
          ),
          const SizedBox(width: 8),
          // Abre las tareas del alumno (el nombre viaja en `extra`).
          FilledButton.tonal(
            onPressed: () => context.go(
              '/tutor/students/${student.id}/activities',
              extra: student.username,
            ),
            child: const Text('Tareas'),
          ),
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

  const _TeacherClassCard({
    required this.schoolClass,
    required this.onTap,
  });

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