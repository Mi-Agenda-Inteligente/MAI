import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import 'center_task_schedule_screen.dart';
import 'center_tasks_screen.dart';

/// Pantalla para elegir el alumno al que asignar una tarea de centro.
class AssignCenterTaskStudentsScreen extends StatefulWidget {
  /// Tipo de tarea de centro que se va a asignar.
  final CenterTaskType task;

  /// Crea la pantalla de selección de alumnos para una tarea de centro.
  const AssignCenterTaskStudentsScreen({super.key, required this.task});

  @override
  State<AssignCenterTaskStudentsScreen> createState() =>
      _AssignCenterTaskStudentsScreenState();
}

class _AssignCenterTaskStudentsScreenState
    extends State<AssignCenterTaskStudentsScreen> {
  List<AppUser> _students = [];
  bool _loading = true;
  String? _error;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<Session>().api;
      final data = await api.getUsers(role: 'Alumno');
      if (!mounted) return;
      final students = data.map(AppUser.fromJson).toList()
        ..sort(
          (a, b) =>
              a.username.toLowerCase().compareTo(b.username.toLowerCase()),
        );
      setState(() => _students = students);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) context.read<Session>().logout();
    } catch (e) {
      debugPrint('Error al cargar alumnos: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar los alumnos.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<AppUser> get _filtered {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return _students;
    return _students
        .where((s) => s.username.toLowerCase().contains(query))
        .toList();
  }

  void _openSchedule(AppUser student) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            AssignCenterTaskScheduleScreen(task: widget.task, student: student),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(widget.task.title),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Asignar "${widget.task.title}"',
                      style: text.headlineMedium,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Buscar alumno...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Limpiar búsqueda',
                              icon: const Icon(Icons.clear),
                              onPressed: () => setState(() => _search.clear()),
                            ),
                    ),
                  ),
                ),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;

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

    final students = _filtered;
    if (students.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text('No hay alumnos que coincidan.', style: text.titleMedium),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
      itemCount: students.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final student = students[i];
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withAlpha(110),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Icon(Icons.person_outline, color: scheme.primary, size: 28),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(student.username, style: text.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      student.classes.isEmpty
                          ? 'Sin clase asignada'
                          : 'Clases: ${student.classes.join(', ')}',
                      style: text.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.tonal(
                onPressed: () => _openSchedule(student),
                child: const Text('Asignar'),
              ),
            ],
          ),
        );
      },
    );
  }
}
