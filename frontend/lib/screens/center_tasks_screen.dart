import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/activity.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import 'assign_center_tasks_screen.dart';
import 'admin_dining_annotations_screen.dart';
import 'admin_menu_delivery_screen.dart';

/// Tipos de tareas de centro disponibles para asignar a alumnos.
enum CenterTaskType {
  /// Reprografía: recoger, imprimir o plastificar material.
  reprography(
    title: 'Reprografía',
    pictoKeyword: 'fotocopiadora',
    description:
        'Recoger material de un aula, imprimirlo, fotocopiarlo o plastificarlo '
        'en el taller y devolverlo al aula.',
    icon: Icons.print_outlined,
  ),
  /// Comedor: recorrer aulas anotando alumnos y dietas.
  diningRoom(
    title: 'Comedor',
    pictoKeyword: 'comedor',
    description:
        'Recorrer las aulas del centro anotando qué alumnos comen en el comedor '
        'y su tipo de dieta.',
    icon: Icons.restaurant_outlined,
  ),
  /// Reparto del menú mensual y anotación de entregas.
  monthlyMenu(
    title: 'Repartir menú mensual',
    pictoKeyword: 'menú',
    description:
        'Repartir el documento impreso con el menú mensual a cada alumno de '
        'cada aula y anotar las entregas.',
    icon: Icons.menu_book_outlined,
  ),
  /// Acompañamiento de una visita guiada al centro.
  visitGuide(
    title: 'Guía de visita',
    pictoKeyword: 'visita',
    description:
        'Acompañar a personas externas durante su visita al centro explicando '
        'qué se hace en cada espacio.',
    icon: Icons.record_voice_over_outlined,
  );

  /// Título visible de la tarea de centro.
  final String title;
  /// Palabra clave para buscar su pictograma en ARASAAC.
  final String pictoKeyword;
  /// Descripción de la tarea para mostrarla al personal.
  final String description;
  /// Icono de reserva de la tarea.
  final IconData icon;

  const CenterTaskType({
    required this.title,
    required this.pictoKeyword,
    required this.description,
    required this.icon,
  });
}

class _CenterTaskAssignment {
  final AppUser student;
  final Activity activity;

  const _CenterTaskAssignment({required this.student, required this.activity});
}

/// Pantalla de tareas de centro con las asignaciones existentes y opciones para asignar más.
class CenterTasksScreen extends StatefulWidget {
  /// Crea la pantalla de tareas de centro.
  const CenterTasksScreen({super.key});

  @override
  State<CenterTasksScreen> createState() => _CenterTasksScreenState();
}

class _CenterTasksScreenState extends State<CenterTasksScreen> {
  final Set<CenterTaskType> _expandedTasks = {};
  final Set<CenterTaskType> _loadingTasks = {};
  final Map<CenterTaskType, String?> _errorsByTask = {};
  final Map<CenterTaskType, List<_CenterTaskAssignment>> _assignmentsByTask =
      {};

  Future<void> _onAssign(CenterTaskType task) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AssignCenterTaskStudentsScreen(task: task),
      ),
    );
    if (!mounted) return;
    if (_expandedTasks.contains(task)) {
      await _loadAssignments(task);
    }
  }

  Future<void> _toggleAssignments(CenterTaskType task) async {
    if (_expandedTasks.contains(task)) {
      setState(() => _expandedTasks.remove(task));
      return;
    }

    setState(() => _expandedTasks.add(task));
    await _loadAssignments(task);
  }

  void _hideAssignments(CenterTaskType task) {
    setState(() => _expandedTasks.remove(task));
  }

  Future<void> _loadAssignments(CenterTaskType task) async {
    setState(() {
      _loadingTasks.add(task);
      _errorsByTask[task] = null;
    });

    final session = context.read<Session>();

    try {
      final usersData = await session.api.getUsers(role: 'Alumno');
      final students = usersData.map(AppUser.fromJson).toList();

      final targetTitle = task.title.toLowerCase().trim();
      final matches = <_CenterTaskAssignment>[];

      for (final student in students) {
        final actsData = await session.api.getActivities(student.id);
        for (final raw in actsData) {
          final act = Activity.fromJson(raw);
          if (!act.done &&
              act.isCenterTask &&
              act.title.toLowerCase().trim() == targetTitle) {
            matches.add(_CenterTaskAssignment(student: student, activity: act));
          }
        }
      }

      matches.sort((a, b) {
        final byAct = a.activity.compareTo(b.activity);
        if (byAct != 0) return byAct;
        return a.student.username.toLowerCase().compareTo(
          b.student.username.toLowerCase(),
        );
      });

      if (!mounted) return;
      setState(() {
        _assignmentsByTask[task] = matches;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorsByTask[task] = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Error cargando asignaciones de ${task.title}: $e');
      if (!mounted) return;
      setState(
        () => _errorsByTask[task] = 'No he podido cargar las asignaciones.',
      );
    } finally {
      if (mounted) {
        setState(() => _loadingTasks.remove(task));
      }
    }
  }

  Future<void> _deleteAssignment(
    CenterTaskType task,
    _CenterTaskAssignment item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar asignación'),
        content: Text(
          '¿Seguro que quieres eliminar "${task.title}" asignada a '
          '${item.student.username} el ${item.activity.dateLabel} '
          '(${item.activity.timeRange})?',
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
      await session.api.deleteActivity(item.student.id, item.activity.id);
      if (!mounted) return;
      setState(() {
        final list = _assignmentsByTask[task];
        if (list != null) {
          list.removeWhere((e) => e.activity.id == item.activity.id);
        }
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Asignación eliminada.')));
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
      if (e.isUnauthorized) session.logout();
    }
  }

  void _onOpenDiningAnnotations() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const AdminDiningAnnotationsScreen(),
      ),
    );
  }

  void _onOpenMenuDelivery() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AdminMenuDeliveryScreen()),
    );
  }

  // Los dos botones de abajo: uno al lado del otro si caben y, en pantallas
  // estrechas (móvil), uno encima del otro.
  Widget _buildBottomButtons() {
    final diningButton = FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
      onPressed: _onOpenDiningAnnotations,
      icon: const Icon(Icons.restaurant_menu_outlined),
      label: const Text('Anotaciones comedor'),
    );
    final menuButton = FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
      onPressed: _onOpenMenuDelivery,
      icon: const Icon(Icons.menu_book_outlined),
      label: const Text('Reparto menús'),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              diningButton,
              const SizedBox(height: 12),
              menuButton,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: diningButton),
            const SizedBox(width: 16),
            Expanded(child: menuButton),
          ],
        );
      },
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
        title: const Text('Tareas del centro'),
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
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Tareas del centro',
                      style: text.headlineMedium,
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
                    children: [
                      for (
                        var i = 0;
                        i < CenterTaskType.values.length;
                        i++
                      ) ...[
                        if (i > 0) const SizedBox(height: 12),
                        _CenterTaskCard(
                          task: CenterTaskType.values[i],
                          isExpanded: _expandedTasks.contains(
                            CenterTaskType.values[i],
                          ),
                          isLoading: _loadingTasks.contains(
                            CenterTaskType.values[i],
                          ),
                          error: _errorsByTask[CenterTaskType.values[i]],
                          assignments:
                              _assignmentsByTask[CenterTaskType.values[i]] ??
                              const [],
                          onAssign: () => _onAssign(CenterTaskType.values[i]),
                          onToggleAssignments: () =>
                              _toggleAssignments(CenterTaskType.values[i]),
                          onHideAssignments: () =>
                              _hideAssignments(CenterTaskType.values[i]),
                          onRetryLoad: () =>
                              _loadAssignments(CenterTaskType.values[i]),
                          onDeleteAssignment: (item) =>
                              _deleteAssignment(CenterTaskType.values[i], item),
                        ),
                      ],
                      const SizedBox(height: 24),
                      _buildBottomButtons(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CenterTaskCard extends StatelessWidget {
  final CenterTaskType task;
  final bool isExpanded;
  final bool isLoading;
  final String? error;
  final List<_CenterTaskAssignment> assignments;
  final VoidCallback onAssign;
  final VoidCallback onToggleAssignments;
  final VoidCallback onHideAssignments;
  final VoidCallback onRetryLoad;
  final ValueChanged<_CenterTaskAssignment> onDeleteAssignment;

  const _CenterTaskCard({
    required this.task,
    required this.isExpanded,
    required this.isLoading,
    required this.error,
    required this.assignments,
    required this.onAssign,
    required this.onToggleAssignments,
    required this.onHideAssignments,
    required this.onRetryLoad,
    required this.onDeleteAssignment,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icono y texto en una fila; ya no comparten fila con los botones,
          // para que en móvil el texto tenga todo el ancho que queda.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(task.icon, color: scheme.primary, size: 28),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(task.title, style: text.titleMedium),
                    const SizedBox(height: 6),
                    Text(task.description, style: text.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Los botones, debajo del texto. Si no caben en una línea, pasan a
          // la siguiente.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonal(
                onPressed: onAssign,
                child: const Text('Asignar'),
              ),
              TextButton.icon(
                onPressed: onToggleAssignments,
                icon: Icon(
                  isExpanded ? Icons.expand_less : Icons.expand_more,
                ),
                label: const Text('Ver asignaciones'),
              ),
            ],
          ),
          if (isExpanded) ...[
            const SizedBox(height: 16),
            Divider(color: scheme.outlineVariant, height: 1),
            const SizedBox(height: 12),
            _buildAssignmentsSection(context),
          ],
        ],
      ),
    );
  }

  Widget _buildAssignmentsSection(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    if (isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (error != null) {
      // El mensaje arriba y los botones debajo (en móvil no caben en fila).
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(error!, style: text.bodyMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: onRetryLoad,
                  child: const Text('Reintentar'),
                ),
                TextButton.icon(
                  onPressed: onHideAssignments,
                  icon: const Icon(Icons.expand_less),
                  label: const Text('Ocultar'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (assignments.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No hay asignaciones activas para esta tarea.',
              style: text.bodyMedium,
            ),
          )
        else
          for (var i = 0; i < assignments.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(Icons.person_outline, color: scheme.primary, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          assignments[i].student.username,
                          style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${assignments[i].activity.dateLabel} · '
                          '${assignments[i].activity.timeRange}',
                          style: text.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Solo el icono (con tooltip) para que no apriete el texto
                  // en móvil.
                  IconButton.outlined(
                    tooltip:
                    'Eliminar la asignación de ${assignments[i].student.username}',
                    style: IconButton.styleFrom(
                      foregroundColor: scheme.error,
                      side: BorderSide(color: scheme.error),
                    ),
                    onPressed: () => onDeleteAssignment(assignments[i]),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ),
          ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: onHideAssignments,
            icon: const Icon(Icons.expand_less),
            label: const Text('Ocultar'),
          ),
        ),
      ],
    );
  }
}
