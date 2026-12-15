import 'package:flutter/material.dart';
import '../widgets/back_button.dart';
import 'assign_center_tasks_screen.dart';

enum CenterTaskType {
  reprography(
    title: 'Reprografía',
    pictoKeyword: 'fotocopiadora',
    description:
    'Recoger material de un aula, imprimirlo, fotocopiarlo o plastificarlo '
        'en el taller y devolverlo al aula.',
    icon: Icons.print_outlined,
  ),
  diningRoom(
    title: 'Comedor',
    pictoKeyword: 'comedor',
    description:
    'Recorrer las aulas del centro anotando qué alumnos comen en el comedor '
        'y su tipo de dieta.',
    icon: Icons.restaurant_outlined,
  ),
  monthlyMenu(
    title: 'Repartir menú mensual',
    pictoKeyword: 'menú',
    description:
    'Repartir el documento impreso con el menú mensual a cada alumno de '
        'cada aula y anotar las entregas.',
    icon: Icons.menu_book_outlined,
  ),
  visitGuide(
    title: 'Guía de visita',
    pictoKeyword: 'visita',
    description:
    'Acompañar a personas externas durante su visita al centro explicando '
        'qué se hace en cada espacio.',
    icon: Icons.record_voice_over_outlined,
  );

  final String title;
  final String pictoKeyword;
  final String description;
  final IconData icon;

  const CenterTaskType({
    required this.title,
    required this.pictoKeyword,
    required this.description,
    required this.icon,
  });
}

class CenterTasksScreen extends StatelessWidget {
  const CenterTasksScreen({super.key});

  void _onAssign(BuildContext context, CenterTaskType task) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AssignCenterTaskStudentsScreen(task: task),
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
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
                    itemCount: CenterTaskType.values.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final task = CenterTaskType.values[i];
                      return _CenterTaskCard(
                        task: task,
                        onAssign: () => _onAssign(context, task),
                      );
                    },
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
  final VoidCallback onAssign;

  const _CenterTaskCard({
    required this.task,
    required this.onAssign,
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
      child: Row(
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
          const SizedBox(width: 12),
          FilledButton.tonal(
            onPressed: onAssign,
            child: const Text('Asignar'),
          ),
        ],
      ),
    );
  }
}