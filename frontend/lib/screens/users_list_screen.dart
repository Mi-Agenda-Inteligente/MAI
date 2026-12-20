import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import 'class_screen.dart';
import 'center_tasks_screen.dart';
import 'menu_types_screen.dart';

/// Listado de usuarios para la administradora (HU-56).
/// Estilo "SIBW": buscador arriba y lista de tarjetas debajo.
class UsersListScreen extends StatefulWidget {
  /// Crea el listado de usuarios de administración.
  const UsersListScreen({super.key});

  @override
  State<UsersListScreen> createState() => _UsersListScreenState();
}

class _UsersListScreenState extends State<UsersListScreen> {
  // region Estado

  // Ancho de pantalla por debajo del cual los botones de la barra de arriba
  // pasan a ser solo icono (en móvil no caben con texto).
  static const _narrowWidth = 760.0;

  // Usuarios cargados de la API.
  List<AppUser> _users = [];

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _error;

  // Texto del buscador y filtros elegidos (se muestran como chips).
  final _search = TextEditingController();
  final Set<String> _selected = {};

  // Usuario que se está eliminando ahora mismo (null = ninguno). Evita que
  // se pulse dos veces la X mientras la API responde.
  String? _deletingId;

  // endregion

  // region Ciclo de vida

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

  Future<void> _openMenuTypes() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const MenuTypesScreen()));
  }

  Future<void> _openCenterTasks() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const CenterTasksScreen()));
    if (mounted) _load();
  }

  Future<void> _openClasses() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ClassesScreen()));
    if (mounted) _load();
  }

  // endregion

  // region Carga de datos

  // Pide los usuarios a GET /users.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<Session>().api;
      final data = await api.getUsers();
      if (!mounted) return;
      setState(() => _users = data.map(AppUser.fromJson).toList());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) context.read<Session>().logout();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // endregion

  // region Navegación

  // HU-38: abre el formulario de alta. Si se creó un usuario, la pantalla
  // del formulario devuelve true y aquí se recarga la lista.
  Future<void> _newUser() async {
    final created = await context.push<bool>('/admin/users/new');
    if (created == true && mounted) _load();
  }

  // HU-40 y HU-56: abre la pantalla de edición del usuario (nombre, rol y
  // clases). Si se guardó algo, devuelve true y aquí se recarga la lista.
  Future<void> _editUser(AppUser user) async {
    final saved = await context.push<bool>('/admin/users/${user.id}/edit');
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Cambios guardados')));
      _load();
    }
  }

  // endregion

  // region Eliminar usuario

  // Pregunta si de verdad se quiere eliminar. Es una baja total y no se puede
  // deshacer, así que el botón por defecto es "Cancelar" y "Eliminar" va en
  // rojo. Devuelve true solo si se confirma.
  Future<bool> _confirmDelete(AppUser user) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final text = Theme.of(ctx).textTheme;
        return AlertDialog(
          title: Semantics(
            header: true,
            child: Text('¿Eliminar a ${user.username} para siempre?'),
          ),
          content: Text(
            'Se borrará la cuenta y todo lo suyo (actividades, tutorías y '
            'clases). No se puede deshacer.',
            style: text.bodyLarge,
          ),
          actionsAlignment: MainAxisAlignment.spaceBetween,
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          actions: [
            // El principal y el que se ve por defecto: cancelar.
            FilledButton(
              autofocus: true,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            // Eliminar, en rojo para que no se pulse sin querer.
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 56),
                backgroundColor: const Color(0xFFC62828),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  // Elimina un usuario (DELETE /users/{id}). Solo desaparece del listado si la
  // API confirma el borrado. Si falla, se avisa del motivo y no se quita nada.
  Future<void> _deleteUser(AppUser user) async {
    if (_deletingId != null) return;

    final ok = await _confirmDelete(user);
    if (!ok || !mounted) return;

    final session = context.read<Session>();
    setState(() => _deletingId = user.id);

    try {
      await session.api.deleteUser(user.id);
      if (!mounted) return;
      setState(() => _users.removeWhere((u) => u.id == user.id));
      _showMessage('Usuario eliminado');
    } on ApiException catch (e) {
      if (!mounted) return;
      _showMessage(e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
      // Si el usuario ya no existía, se recarga para que desaparezca.
      if (e.statusCode == 404) _load();
    } finally {
      if (mounted) setState(() => _deletingId = null);
    }
  }

  // Aviso breve abajo (el lector de pantalla lo anuncia).
  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Semantics(liveRegion: true, child: Text(message))),
      );
  }

  // endregion

  // region Filtrado

  // Filtros que se ofrecen: los roles y las clases que existen.
  List<String> get _allFilters {
    final classes = _users
        .expand((u) => u.classes)
        .where((c) => c.isNotEmpty)
        .toSet();
    return [...UserRole.values.map((r) => r.label), 'Tutor', ...classes];
  }

  // Usuarios que cumplen el buscador y TODOS los filtros elegidos.
  List<AppUser> get _filtered {
    final query = _search.text.trim().toLowerCase();
    return _users.where((u) {
      final matchesName = u.username.toLowerCase().contains(query);
      final matchesFilters = _selected.every(u.filterKeys.contains);
      return matchesName && matchesFilters;
    }).toList();
  }

  // Abre la lista de filtros desde abajo. Trabaja sobre una copia
  // y solo la aplica al pulsar "Aplicar".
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

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    // En pantallas estrechas (móvil) los botones de arriba van solo con icono.
    final narrow = MediaQuery.of(context).size.width < _narrowWidth;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Usuarios'),
        // Color fijo, siempre visible y más claro que el que salía al scrollear.
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
        // Que no cambie de color al hacer scroll.
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        actions: narrow
            ? [
          IconButton(
            tooltip: 'Gestión de menús',
            onPressed: _openMenuTypes,
            icon: const Icon(Icons.restaurant_menu_outlined),
          ),
          IconButton(
            tooltip: 'Tareas del centro',
            onPressed: _openCenterTasks,
            icon: const Icon(Icons.assignment_ind_outlined),
          ),
          IconButton(
            tooltip: 'Clases',
            onPressed: _openClasses,
            icon: const Icon(Icons.groups),
          ),
          IconButton(
            tooltip: 'Salir',
            onPressed: session.logout,
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 4),
        ]
            : [
          TextButton.icon(
            onPressed: _openMenuTypes,
            icon: const Icon(Icons.restaurant_menu_outlined),
            label: const Text('Gestión de menús'),
          ),
          TextButton.icon(
            onPressed: _openCenterTasks,
            icon: const Icon(Icons.assignment_ind_outlined),
            label: const Text('Tareas del centro'),
          ),
          TextButton.icon(
            onPressed: _openClasses,
            icon: const Icon(Icons.groups),
            label: const Text('Clases'),
          ),
          TextButton(onPressed: session.logout, child: const Text('Salir')),
        ],
      ),
      // HU-38: botón para dar de alta un usuario nuevo.
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newUser,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo usuario'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSearchBar(),
                _buildChips(),
                const SizedBox(height: 8),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Buscador y botón de filtros.
  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Usuario...',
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
    );
  }

  // Filtros elegidos, con una X para quitar cada uno.
  Widget _buildChips() {
    if (_selected.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        children: [
          for (final f in _selected)
            InputChip(
              label: Text(f),
              deleteButtonTooltipMessage: 'Quitar filtro $f',
              onDeleted: () => setState(() => _selected.remove(f)),
            ),
        ],
      ),
    );
  }

  // Contenido principal: cargando, error, vacío o la lista.
  Widget _buildBody() {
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

    final users = _filtered;
    if (users.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'No hay usuarios que coincidan.',
          style: theme.textTheme.titleMedium,
        ),
      );
    }

    // La administradora no puede eliminarse a sí misma (se quedaría sin
    // sesión): su X sale desactivada.
    final selfId = context.watch<Session>().user?.id;

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: users.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      // HU-40: al pulsar el lápiz de una tarjeta se edita ese usuario.
      itemBuilder: (_, i) => _UserCard(
        user: users[i],
        onEdit: () => _editUser(users[i]),
        // null = X desactivada (es ella misma o ya se está eliminando a alguien).
        onDelete: (users[i].id == selfId || _deletingId != null)
            ? null
            : () => _deleteUser(users[i]),
      ),
    );
  }

  // endregion
}

// region Tarjeta de usuario

// Una tarjeta del listado: datos a la izquierda, botón "Tareas" en medio
// y, a la derecha, lápiz (editar) y persona (tutores). La X de eliminar
// sobresale de la esquina superior derecha de la tarjeta.
class _UserCard extends StatelessWidget {
  final AppUser user;

  // Se llama al pulsar el lápiz (la pantalla decide qué hacer).
  final VoidCallback onEdit;

  // Se llama al pulsar la X. Si es null, la X sale desactivada.
  final VoidCallback? onDelete;

  const _UserCard({
    required this.user,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isStudent = user.role == UserRole.student;

    // Tamaño de los botones redondos grandes (lápiz y persona).
    final bigButton = IconButton.styleFrom(minimumSize: const Size(56, 56));

    // El Stack apila la X encima de la tarjeta.
    return Stack(
      children: [
        // region Tarjeta
        // El margen de arriba y de la derecha deja sitio a la X para que
        // sobresalga de la esquina sin salirse del Stack (así se puede pulsar).
        Padding(
          padding: const EdgeInsets.only(top: 10, right: 10),
          child: Container(
            width: double.infinity,
            // Más relleno arriba para que el lápiz no choque con la X.
            padding: const EdgeInsets.fromLTRB(16, 36, 16, 16),
            decoration: BoxDecoration(
              // Pastel y sin contorno.
              color: scheme.primaryContainer.withAlpha(110),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // region Datos del usuario
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Usuario: ${user.username}',
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text('Rol: ${user.roleLabel}', style: text.bodyLarge),
                      const SizedBox(height: 4),
                      Text(
                        user.classes.isEmpty
                            ? 'Clases: ninguna'
                            : 'Clases: ${user.classes.join(', ')}',
                        style: text.bodyLarge,
                      ),
                    ],
                  ),
                ),
                // endregion

                // region Botón "Tareas" (solo alumnos)
                if (isStudent) ...[
                  const SizedBox(width: 12),
                  FilledButton.tonal(
                    onPressed: () => context.go(
                      '/admin/users/${user.id}/activities',
                      extra: user.username,
                    ),
                    child: const Text('Tareas'),
                  ),
                ],
                // endregion

                // region Columna de iconos: lápiz y persona
                const SizedBox(width: 12),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Editar usuario (HU-40 y HU-56): nombre, rol y clases.
                    IconButton.filledTonal(
                      tooltip: 'Editar a ${user.username}',
                      style: bigButton,
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit),
                    ),
                    // Tutores del alumno (solo alumnos).
                    if (isStudent) ...[
                      const SizedBox(height: 8),
                      IconButton.filledTonal(
                        tooltip: 'Ver tutores de ${user.username}',
                        style: bigButton,
                        // HU-43: abre los tutores del alumno (nombre en
                        // `extra`).
                        // TODO: la pantalla usa datos de ejemplo hasta que
                        // la API tenga endpoints de tutoría.
                        onPressed: () => context.go(
                          '/admin/users/${user.id}/tutors',
                          extra: user.username,
                        ),
                        icon: const Icon(Icons.person),
                      ),
                    ],
                  ],
                ),
                // endregion
              ],
            ),
          ),
        ),
        // endregion

        // region Botón X (eliminar usuario)
        // Pide confirmación antes de borrar. Desactivado en la propia cuenta
        // de la administradora.
        Positioned(
          top: 0,
          right: 0,
          child: IconButton.filledTonal(
            tooltip: onDelete == null
                ? 'No se puede eliminar a ${user.username}'
                : 'Eliminar a ${user.username}',
            visualDensity: VisualDensity.compact,
            onPressed: onDelete,
            icon: const Icon(Icons.close),
          ),
        ),
        // endregion
      ],
    );
  }
}

// endregion
