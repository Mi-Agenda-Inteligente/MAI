import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../models/app_user.dart';
import '../state/session.dart';

class UsersListScreen extends StatefulWidget {
  const UsersListScreen({super.key});

  @override
  State<UsersListScreen> createState() => _UsersListScreenState();
}

class _UsersListScreenState extends State<UsersListScreen> {
  static const _allFilters = [
    'Alumno',
    'Tutor',
    'Familiar',
    'Profesor',
    'Motriz',
    'Visual',
    'Auditiva',
  ];

  // TODO: cargar de la API cuando exista el endpoint de usuarios.
  // No es const para poder quitar usuarios de la lista de ejemplo.
  final List<AppUser> _users = [
    const AppUser(
      id: 1,
      name: 'Lucía Pérez',
      role: UserRole.student,
      tags: ['Motriz'],
    ),
    const AppUser(
      id: 2,
      name: 'Pablo Ruiz',
      role: UserRole.student,
      tags: ['Visual'],
    ),
    const AppUser(id: 3, name: 'Marta Gil', role: UserRole.student),
    const AppUser(
      id: 4,
      name: 'Ana Pérez',
      role: UserRole.tutor,
      tutorKind: TutorKind.family,
    ),
    const AppUser(
      id: 5,
      name: 'Carlos Soto',
      role: UserRole.tutor,
      tutorKind: TutorKind.teacher,
    ),
  ];

  final _search = TextEditingController();
  final Set<String> _selected = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<AppUser> get _filtered {
    final query = _search.text.trim().toLowerCase();
    return _users.where((u) {
      final matchesName = u.name.toLowerCase().contains(query);
      // Deben cumplirse todos los filtros elegidos.
      final matchesFilters = _selected.every(u.filterKeys.contains);
      return matchesName && matchesFilters;
    }).toList();
  }

  /// Pide confirmación y, si se acepta, quita al usuario de la lista.
  Future<void> _confirmDelete(AppUser user) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Seguro que quieres eliminar a este usuario?'),
        content: Text(user.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (ok == true) {
      // TODO: eliminar con la API cuando exista el endpoint.
      // TODO: confirmar con el grupo qué HU cubre esto (HU-53 / HU-02).
      setState(() => _users.removeWhere((u) => u.id == user.id));
    }
  }

  Future<void> _openFilters() async {
    final temp = {..._selected};
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              Text('Filtros', style: Theme.of(context).textTheme.titleLarge),
              for (final f in _allFilters)
                CheckboxListTile(
                  title: Text(f),
                  value: temp.contains(f),
                  onChanged: (v) => setSheet(() {
                    v == true ? temp.add(f) : temp.remove(f);
                  }),
                ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => Navigator.pop(context, temp),
                child: const Text('Aplicar'),
              ),
            ],
          ),
        ),
      ),
    );

    if (result != null) {
      setState(() {
        _selected
          ..clear()
          ..addAll(result);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final theme = Theme.of(context);
    final users = _filtered;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Usuarios'),
        actions: [
          TextButton(onPressed: session.logout, child: const Text('Salir')),
        ],
      ),
      // Solo la administradora da de alta usuarios (HU-38).
      floatingActionButton: session.isAdmin
          ? FloatingActionButton.extended(
        onPressed: () {
          // TODO: pantalla de alta de usuario (HU-38).
        },
        icon: const Icon(Icons.add),
        label: const Text('Nuevo usuario'),
      )
          : null,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topLeft, // regla general: tutor/admin a la izquierda
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            hintText: 'Nombre...',
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        onPressed: _openFilters,
                        icon: const Icon(Icons.filter_list),
                        label: const Text('Filtros'),
                      ),
                    ],
                  ),
                ),
                if (_selected.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final f in _selected)
                          InputChip(
                            label: Text(f),
                            deleteButtonTooltipMessage: 'Quitar filtro $f',
                            onDeleted: () =>
                                setState(() => _selected.remove(f)),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Expanded(
                  child: users.isEmpty
                      ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No hay usuarios que coincidan.',
                      style: theme.textTheme.titleMedium,
                    ),
                  )
                      : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 96),
                    itemCount: users.length,
                    separatorBuilder: (_, __) =>
                    const SizedBox(height: 4),
                    itemBuilder: (_, i) => _UserCard(
                      user: users[i],
                      onDelete: () => _confirmDelete(users[i]),
                    ),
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

class _UserCard extends StatelessWidget {
  final AppUser user;
  final VoidCallback onDelete;
  const _UserCard({required this.user, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isStudent = user.role == UserRole.student;

    // Permisos: lápiz y X solo admin; persona, admin o tutor asociado.
    final canEdit = session.isAdmin;
    final canDelete = session.isAdmin;
    final canManageTutors = isStudent && session.canManageTutorsOf(user.id);

    // Tamaño cómodo para tocar (≥ 56 dp).
    const iconButtonSize = BoxConstraints(minWidth: 56, minHeight: 56);

    final card = Container(
      // Si hay X en la esquina, se deja más aire arriba para no tapar nada.
      padding: EdgeInsets.fromLTRB(16, canDelete ? 28 : 16, 16, 16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Izquierda: datos del usuario.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Nombre: ${user.name}', style: text.titleMedium),
                const SizedBox(height: 4),
                Text('Rol: ${user.roleLabel}', style: text.bodyLarge),
                const SizedBox(height: 4),
                Text(
                  user.tags.isEmpty
                      ? 'Etiquetas: ninguna'
                      : 'Etiquetas: ${user.tags.join(', ')}',
                  style: text.bodyLarge,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Derecha: botón "Tareas" y, a su lado, lápiz y persona
          // apilados en vertical.
          if (isStudent) ...[
            FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
              onPressed: () => context.go(
                '/admin/users/${user.id}/activities',
                extra: user.name,
              ),
              child: const Text('Tareas'),
            ),
            const SizedBox(width: 12),
          ],
          if (canEdit || canManageTutors)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canEdit)
                  IconButton.filledTonal(
                    tooltip: 'Editar a ${user.name}',
                    iconSize: 28,
                    constraints: iconButtonSize,
                    onPressed: () {
                      // TODO: pantalla de edición (HU-40).
                    },
                    icon: const Icon(Icons.edit),
                  ),
                if (canEdit && canManageTutors) const SizedBox(height: 8),
                if (canManageTutors)
                  IconButton.filledTonal(
                    tooltip: 'Ver tutores de ${user.name}',
                    iconSize: 28,
                    constraints: iconButtonSize,
                    onPressed: () => context.go(
                      '/admin/users/${user.id}/tutors',
                      extra: user.name,
                    ),
                    icon: const Icon(Icons.person),
                  ),
              ],
            ),
        ],
      ),
    );

    if (!canDelete) return card;

    // La X va en la esquina superior derecha, medio fuera de la tarjeta.
    // Se deja un margen alrededor de la tarjeta para que la X quede dentro
    // del área del Stack y se pueda pulsar (Flutter no detecta toques
    // fuera de los límites del widget padre).
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 20, right: 20),
          child: card,
        ),
        Positioned(
          top: 0,
          right: 0,
          child: Semantics(
            button: true,
            label: 'Eliminar a ${user.name}',
            excludeSemantics: true,
            child: Tooltip(
              message: 'Eliminar a ${user.name}',
              child: InkResponse(
                onTap: onDelete,
                radius: 28,
                // Zona táctil de 56 dp aunque el círculo se vea pequeño.
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.close,
                        size: 20,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}