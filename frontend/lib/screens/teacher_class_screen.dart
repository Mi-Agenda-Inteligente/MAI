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

// Vista de una clase para el profesor:
// - Muestra las tareas de la clase (agrupadas para no repetirlas por alumno).
// - Permite crear nuevas tareas para la clase.
// - Permite modificar las tareas existentes en todos los alumnos de la clase.
class TeacherClassScreen extends StatefulWidget {
  final String className;

  const TeacherClassScreen({super.key, required this.className});

  @override
  State<TeacherClassScreen> createState() => _TeacherClassScreenState();
}

class _TeacherClassScreenState extends State<TeacherClassScreen> {
  List<AppUser> _students = [];
  List<_ClassActivityGroup> _groups = [];

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final session = context.read<Session>();
    final api = session.api;

    try {
      final allStudents = await loadAllStudents(session);
      final classStudents = allStudents
          .where((s) => inClass(s, widget.className))
          .toList();

      final bySignature = <String, _ClassActivityGroup>{};
      for (final student in classStudents) {
        final raw = await api.getActivities(student.id);
        for (final json in raw) {
          final act = Activity.fromJson(json);
          final sig = _signature(act);
          final group = bySignature.putIfAbsent(
            sig,
                () => _ClassActivityGroup(representative: act, copies: []),
          );
          group.copies.add((studentId: student.id, activity: act));
        }
      }

      final sortedGroups = bySignature.values.toList()
        ..sort((a, b) => a.representative.compareTo(b.representative));

      if (!mounted) return;
      setState(() {
        _students = classStudents;
        _groups = sortedGroups;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Error al cargar la clase ${widget.className}: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar las tareas de la clase.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _signature(Activity a) {
    return [
      a.title,
      a.description,
      a.titlePictos.join(','),
      a.descriptionPictos.join(','),
      a.startDate.toIso8601String(),
      a.endDate.toIso8601String(),
      a.start,
      a.end,
    ].join('|');
  }

  Future<void> _addClassActivity() async {
    if (_students.isEmpty) return;
    final saved = await context.push<bool>(
      '/activities/form',
      extra: ActivityFormArgs(studentId: _students.first.id),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _editClassActivity(_ClassActivityGroup group) async {
    if (group.copies.isEmpty) return;
    final first = group.copies.first;

    final saved = await context.push<bool>(
      '/activities/form',
      extra: ActivityFormArgs(
        studentId: first.studentId,
        activity: first.activity,
      ),
    );

    if (saved != true || !mounted) return;

    if (group.copies.length > 1) {
      final api = context.read<Session>().api;
      try {
        final updatedJson = await api.getActivity(
          first.studentId,
          first.activity.id,
        );
        final updated = Activity.fromJson(updatedJson);
        final desc = Activity.encodeText(updated.title, updated.description);
        final pictos = Activity.encodePictos(
          updated.titlePictos,
          updated.descriptionPictos,
        );

        final startParts = updated.start.split(':');
        final endParts = updated.end.split(':');
        final startStr = ApiClient.formatApiDateTime(
          updated.startDate,
          int.parse(startParts[0]),
          int.parse(startParts[1]),
        );
        final endStr = ApiClient.formatApiDateTime(
          updated.endDate,
          int.parse(endParts[0]),
          int.parse(endParts[1]),
        );

        for (final copy in group.copies.skip(1)) {
          await api.updateActivity(
            copy.studentId,
            copy.activity.id,
            pictogramas: pictos,
            start: startStr,
            end: endStr,
            description: desc,
          );
        }
      } catch (e) {
        debugPrint('Error sincronizando edición en la clase: $e');
      }
    }

    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: () => context.go('/tutor')),
        title: Text('Clase ${widget.className}'),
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Tareas de ${widget.className}',
                style: text.headlineMedium,
              ),
            ),
            FilledButton.icon(
              onPressed: _students.isEmpty ? null : _addClassActivity,
              icon: const Icon(Icons.add),
              label: const Text('Añadir tarea'),
            ),
          ],
        ),
        if (_students.isEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'No tienes alumnos asignados en esta clase para crear tareas.',
            style: text.bodyMedium,
          ),
        ],
        const SizedBox(height: 24),
        if (_groups.isEmpty)
          Text(
            'Todavía no hay tareas en esta clase.',
            style: text.titleMedium,
          )
        else
          for (final group in _groups) ...[
            ActivityCard(
              activity: group.representative,
              onEdit: () => _editClassActivity(group),
            ),
            const SizedBox(height: 24),
          ],
      ],
    );
  }
}

class _ClassActivityGroup {
  final Activity representative;
  final List<({String studentId, Activity activity})> copies;

  _ClassActivityGroup({
    required this.representative,
    required this.copies,
  });
}