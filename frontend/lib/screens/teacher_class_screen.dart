import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/activity.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../utils/class_utils.dart';
import '../widgets/back_button.dart';
import 'activities_screen.dart';
import 'activity_form_screen.dart';

/// Pantalla de una clase vista por su profesor: alumnos, actividades y acceso a sus alumnos tutorizados.
class TeacherClassScreen extends StatefulWidget {
  /// Clase que se muestra, con su id y miembros.
  final SchoolClass schoolClass;

  /// Crea la pantalla de la clase indicada.
  const TeacherClassScreen({super.key, required this.schoolClass});

  @override
  State<TeacherClassScreen> createState() => _TeacherClassScreenState();
}

class _TeacherClassScreenState extends State<TeacherClassScreen> {
  List<AppUser> _classStudents = [];
  Set<String> _tutoredIds = {};
  List<Activity> _activities = [];

  bool _loading = true;
  String? _error;

  String get _className => widget.schoolClass.name;

  @override
  void initState() {
    super.initState();
    _classStudents = widget.schoolClass.students;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final session = context.read<Session>();
    final api = session.api;
    final classId = widget.schoolClass.id;

    try {
      // 1. Todos los alumnos de la clase (GET /class/{id}/alum).
      List<AppUser> allInClass;
      if (classId != null) {
        final rawMembers = await api.getClassStudents(classId);
        allInClass =
            rawMembers
                .map(
                  (m) => AppUser(
                    id: m['id'] as String,
                    username: m['username'] as String,
                    role: UserRole.student,
                    classes: [_className],
                  ),
                )
                .toList()
              ..sort(
                (a, b) => a.username.toLowerCase().compareTo(
                  b.username.toLowerCase(),
                ),
              );
      } else {
        allInClass = widget.schoolClass.students;
      }

      // 2. Alumnos tutorizados para saber en cuáles se puede entrar a su agenda.
      final tutored = await loadAllStudents(session);
      final tutoredIds = tutored.map((s) => s.id).toSet();

      // 3. Tareas asociadas directamente a la clase (GET /class/{id}/act).
      final activities = <Activity>[];
      if (classId != null) {
        final rawActs = await api.getClassActivities(classId);
        for (final item in rawActs) {
          activities.add(Activity.fromJson(item as Map<String, dynamic>));
        }
        activities.sort();
      }

      if (!mounted) return;
      setState(() {
        _classStudents = allInClass;
        _tutoredIds = tutoredIds;
        _activities = activities;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Error al cargar la clase $_className: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar los datos de la clase.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addClassActivity() async {
    final classId = widget.schoolClass.id;
    if (classId == null) return;
    final saved = await context.push<bool>(
      '/activities/form',
      extra: ActivityFormArgs(classId: classId),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _editClassActivity(Activity activity) async {
    final classId = widget.schoolClass.id;
    if (classId == null) return;
    final saved = await context.push<bool>(
      '/activities/form',
      extra: ActivityFormArgs(classId: classId, activity: activity),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _deleteClassActivity(Activity activity) async {
    final classId = widget.schoolClass.id;
    if (classId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar tarea de clase'),
        content: Text(
          '¿Seguro que quieres eliminar "${activity.displayTitle}"? '
          'Desaparecerá de la agenda de todos los alumnos de $_className.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final session = context.read<Session>();
    try {
      await session.api.deleteClassActivity(classId, activity.id);
      if (!mounted) return;
      setState(() => _activities.removeWhere((a) => a.id == activity.id));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Tarea de clase eliminada.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isUnauthorized) {
        session.logout();
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: () => context.go('/tutor')),
        title: Text('Clase $_className'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: _buildBody(text),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(TextTheme text) {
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
              child: Text(_error!, style: text.titleMedium),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _load, child: const Text('Reintentar')),
          ],
        ),
      );
    }

    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
      children: [
        // Sección 1: Todos los alumnos de la clase
        Semantics(
          header: true,
          child: Text(
            'Alumnos (${_classStudents.length})',
            style: text.headlineMedium,
          ),
        ),
        const SizedBox(height: 12),
        if (_classStudents.isEmpty)
          Text(
            'Todavía no hay alumnos asignados a esta clase.',
            style: text.bodyLarge,
          )
        else
          for (final student in _classStudents) ...[
            _ClassStudentTile(
              student: student,
              isTutored: _tutoredIds.contains(student.id),
              scheme: scheme,
              text: text,
              onTap: _tutoredIds.contains(student.id)
                  ? () => context.go(
                      '/tutor/students/${student.id}/activities',
                      extra: student.username,
                    )
                  : null,
            ),
            const SizedBox(height: 12),
          ],

        const SizedBox(height: 28),

        // Sección 2: Tareas de la clase
        Semantics(
          header: true,
          child: Text('Tareas de $_className', style: text.headlineMedium),
        ),
        const SizedBox(height: 16),
        if (_activities.isEmpty)
          Text('Todavía no hay tareas en esta clase.', style: text.titleMedium)
        else
          for (final activity in _activities) ...[
            Stack(
              children: [
                ActivityCard(
                  activity: activity,
                  onEdit: () => _editClassActivity(activity),
                ),
                Positioned(
                  top: 96,
                  right: 28,
                  child: IconButton.filled(
                    tooltip: 'Eliminar "${activity.displayTitle}"',
                    iconSize: 28,
                    constraints: const BoxConstraints(
                      minWidth: 56,
                      minHeight: 56,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                    ),
                    onPressed: () => _deleteClassActivity(activity),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        if (_activities.isEmpty) const SizedBox(height: 24),
        // Botón al final de la sección, a todo el ancho: no puede desbordar.
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: widget.schoolClass.id == null
                ? null
                : _addClassActivity,
            icon: const Icon(Icons.add),
            label: const Text('Añadir tarea'),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _ClassStudentTile extends StatelessWidget {
  final AppUser student;
  final bool isTutored;
  final ColorScheme scheme;
  final TextTheme text;
  final VoidCallback? onTap;

  const _ClassStudentTile({
    required this.student,
    required this.isTutored,
    required this.scheme,
    required this.text,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withAlpha(110),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(Icons.person_outline, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(child: Text(student.username, style: text.titleMedium)),
            if (isTutored) ...[
              Text(
                'Tutorizado',
                style: text.labelMedium?.copyWith(color: scheme.primary),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ],
        ),
      ),
    );
  }
}