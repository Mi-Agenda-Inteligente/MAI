import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/app_user.dart';

/// HU-43: tutores asociados a un alumno.
class StudentTutorsScreen extends StatefulWidget {
  final String studentName;
  const StudentTutorsScreen({super.key, required this.studentName});

  @override
  State<StudentTutorsScreen> createState() => _StudentTutorsScreenState();
}

class _StudentTutorsScreenState extends State<StudentTutorsScreen> {
  // TODO: cargar de la API cuando exista el endpoint de tutores.
  // El segundo valor de cada pareja es el nº de actividades asociadas.
  final List<(AppUser, int)> _tutors = [
    (
    const AppUser(
      id: 4,
      name: 'Ana Pérez',
      role: UserRole.tutor,
      tutorKind: TutorKind.family,
    ),
    3,
    ),
    (
    const AppUser(
      id: 5,
      name: 'Carlos Soto',
      role: UserRole.tutor,
      tutorKind: TutorKind.teacher,
    ),
    1,
    ),
  ];

  // TODO: cargar de la API todos los tutores existentes.
  static const _allTutors = [
    AppUser(
      id: 4,
      name: 'Ana Pérez',
      role: UserRole.tutor,
      tutorKind: TutorKind.family,
    ),
    AppUser(
      id: 5,
      name: 'Carlos Soto',
      role: UserRole.tutor,
      tutorKind: TutorKind.teacher,
    ),
    AppUser(
      id: 6,
      name: 'Laura Gómez',
      role: UserRole.tutor,
      tutorKind: TutorKind.family,
    ),
    AppUser(
      id: 7,
      name: 'Javier Ortiz',
      role: UserRole.tutor,
      tutorKind: TutorKind.teacher,
    ),
    AppUser(
      id: 8,
      name: 'Rosa Martín',
      role: UserRole.tutor,
      tutorKind: TutorKind.family,
    ),
  ];

  /// Tutores que todavía no están asociados a este alumno.
  List<AppUser> get _candidates {
    final linked = _tutors.map((t) => t.$1.id).toSet();
    return _allTutors.where((t) => !linked.contains(t.id)).toList();
  }

  /// Pide confirmación y, si se acepta, quita al tutor de la lista.
  Future<void> _confirmRemove(AppUser tutor) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Seguro que quieres desasociar a este tutor?'),
        content: Text(tutor.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Desasociar'),
          ),
        ],
      ),
    );

    if (ok == true) {
      // TODO: desasociar con la API cuando exista el endpoint.
      setState(() => _tutors.removeWhere((t) => t.$1.id == tutor.id));
    }
  }

  /// Abre la hoja inferior para elegir un tutor y asociarlo.
  /// PROVISIONAL: el boceto no dibuja este paso; cambiar cuando el
  /// grupo lo diseñe.
  Future<void> _openAddSheet() async {
    final chosen = await showModalBottomSheet<AppUser>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddTutorSheet(candidates: _candidates),
    );

    if (chosen != null) {
      // TODO: asociar con la API cuando exista el endpoint.
      setState(() => _tutors.add((chosen, 0)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final n = _tutors.length;
    // Singular solo si n == 1 (plural si n != 1).
    final countLabel = n == 1 ? '1 tutor asociado' : '$n tutores asociados';

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin'),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topLeft, // regla general: tutor/admin a la izquierda
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Tutores de ${widget.studentName}',
                    style: text.headlineMedium,
                  ),
                ),
                const SizedBox(height: 4),
                Text(countLabel, style: text.titleMedium),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 56),
                    ),
                    onPressed: _openAddSheet,
                    icon: const Icon(Icons.add),
                    label: const Text('Añadir tutor'),
                  ),
                ),
                const SizedBox(height: 16),
                if (_tutors.isEmpty)
                  Text(
                    'Este alumno no tiene tutores asociados.',
                    style: text.bodyLarge,
                  )
                else
                  for (final (tutor, activities) in _tutors) ...[
                    _TutorCard(
                      tutor: tutor,
                      activities: activities,
                      onRemove: () => _confirmRemove(tutor),
                      onOpenActivities: () {
                        // TODO: el boceto no indica a dónde lleva la flecha.
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Hoja inferior con buscador y lista de tutores que se pueden añadir.
class _AddTutorSheet extends StatefulWidget {
  final List<AppUser> candidates;
  const _AddTutorSheet({required this.candidates});

  @override
  State<_AddTutorSheet> createState() => _AddTutorSheetState();
}

class _AddTutorSheetState extends State<_AddTutorSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<AppUser> get _filtered {
    final query = _search.text.trim().toLowerCase();
    return widget.candidates
        .where((t) => t.name.toLowerCase().contains(query))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final list = _filtered;

    return SafeArea(
      child: Padding(
        // Sube la hoja cuando aparece el teclado.
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Añadir tutor', style: text.titleLarge),
              const SizedBox(height: 12),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Nombre...',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No hay tutores que se puedan añadir.',
                    style: text.bodyLarge,
                  ),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final t in list)
                        ListTile(
                          minTileHeight: 56,
                          leading: const Icon(Icons.person),
                          title: Text(t.name),
                          subtitle: Text(
                            t.tutorKind == TutorKind.teacher
                                ? 'Profesor'
                                : 'Familiar',
                          ),
                          onTap: () => Navigator.pop(context, t),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TutorCard extends StatelessWidget {
  final AppUser tutor;
  final int activities;
  final VoidCallback onRemove;
  final VoidCallback onOpenActivities;

  const _TutorCard({
    required this.tutor,
    required this.activities,
    required this.onRemove,
    required this.onOpenActivities,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    // Etiqueta corta, como en el boceto ("Profesor").
    final kindLabel =
    tutor.tutorKind == TutorKind.teacher ? 'Profesor' : 'Familiar';
    final activitiesLabel = activities == 1
        ? '1 actividad asociada'
        : '$activities actividades asociadas';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // TODO: sustituir por la foto real del tutor.
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.person, size: 36, color: scheme.primary),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tutor.name, style: text.titleMedium),
                    const SizedBox(height: 4),
                    Text(kindLabel, style: text.bodyLarge),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Desasociar a ${tutor.name}',
                iconSize: 28,
                constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
                onPressed: onRemove,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Text(activitiesLabel, style: text.bodyLarge)),
              IconButton.filledTonal(
                tooltip: 'Ver actividades de ${tutor.name}',
                iconSize: 28,
                constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
                onPressed: onOpenActivities,
                icon: const Icon(Icons.arrow_forward),
              ),
            ],
          ),
        ],
      ),
    );
  }
}