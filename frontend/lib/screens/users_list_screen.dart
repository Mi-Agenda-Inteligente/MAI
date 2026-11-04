import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/app_user.dart';
import '../state/session.dart';

// Listado de usuarios para la administradora (HU-56).
// Estilo "SIBW": buscador arriba y lista de tarjetas debajo.
class UsersListScreen extends StatefulWidget {
  const UsersListScreen({super.key});

  @override
  State<UsersListScreen> createState() => _UsersListScreenState();
}

class _UsersListScreenState extends State<UsersListScreen> {
  // region Estado

  // Usuarios cargados de la API.
  List<AppUser> _users = [];

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _error;

  // Texto del buscador y filtros elegidos (se muestran como chips).
  final _search = TextEditingController();
  final Set<String> _selected = {};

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

  // endregion

  // region Edición de rol

  // HU-40: cambia el rol de un usuario con POST /users/{id}/role.
  // Pasos: 1) elegir el rol, 2) pedir la clase si hace falta, 3) guardar.
  Future<void> _editRole(AppUser user) async {
    // 1) Diálogo con los roles. Devuelve el elegido, o null si se cancela.
    final newRole = await showDialog<UserRole>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Rol de ${user.username}'),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Una fila por cada rol; el actual sale marcado con un check.
            for (final r in UserRole.values)
              ListTile(
                title: Text(r.label),
                selected: r == user.role,
                trailing: r == user.role ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, r),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );

    // Cancelado o sin cambios: no se hace nada.
    if (newRole == null || newRole == user.role) return;
    if (!mounted) return;

    // 2) Alumnos y profesores necesitan clase. Si el usuario ya tiene una
    // se reutiliza; si no, se pregunta (la API respondería 422 sin ella).
    String? className = user.className;
    final needsClass =
        newRole == UserRole.student || newRole == UserRole.teacher;
    if (needsClass && (className == null || className.isEmpty)) {
      className = await showDialog<String>(
        context: context,
        builder: (context) => _ClassDialog(role: newRole),
      );
      // Si cancela la clase, se cancela todo el cambio.
      if (className == null) return;
      if (!mounted) return;
    }

    // 3) Guardar en la API. Los textos de error (409, 422...) ya vienen
    // listos para mostrar desde ApiClient.changeRole.
    try {
      await context.read<Session>().api.changeRole(
        user.id,
        newRole.apiName,
        className: className,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${user.username} ahora es ${newRole.label}')),
      );
      // Se recarga para que la tarjeta muestre el rol nuevo.
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) context.read<Session>().logout();
    }
  }

  // endregion

  // region Filtrado

  // Filtros que se ofrecen: los roles y las clases que existen.
  List<String> get _allFilters {
    final classes = _users
        .map((u) => u.className)
        .whereType<String>()
        .where((c) => c.isNotEmpty)
        .toSet();
    return [
      ...UserRole.values.map((r) => r.label),
      'Tutor',
      ...classes,
    ];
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Usuarios'),
        actions: [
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
        // Regla general: menús de tutor/admin alineados a la izquierda.
        child: Align(
          alignment: Alignment.topLeft,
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

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: users.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      // HU-40: al pulsar el lápiz de una tarjeta se edita el rol de ese usuario.
      itemBuilder: (_, i) => _UserCard(
        user: users[i],
        onEdit: () => _editRole(users[i]),
      ),
    );
  }

// endregion
}

// region Diálogo de clase

// Pide la clase cuando el nuevo rol la necesita (alumno o profesor) y el
// usuario no tiene ninguna. Devuelve el texto escrito, o null si se cancela.
// Es un widget aparte para que el controlador se libere solo al cerrarse.
class _ClassDialog extends StatefulWidget {
  final UserRole role;
  const _ClassDialog({required this.role});

  @override
  State<_ClassDialog> createState() => _ClassDialogState();
}

class _ClassDialogState extends State<_ClassDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // Devuelve la clase escrita; si está vacía no hace nada.
  void _accept() {
    final value = _controller.text.trim();
    if (value.isNotEmpty) Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Clase del ${widget.role.label.toLowerCase()}'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Clase...'),
        onSubmitted: (_) => _accept(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _accept, child: const Text('Aceptar')),
      ],
    );
  }
}

// endregion

// region Tarjeta de usuario

// Una tarjeta del listado: datos a la izquierda, botón "Tareas" en medio
// y, a la derecha, lápiz (editar) y persona (tutores). La X de eliminar
// sobresale de la esquina superior derecha de la tarjeta.
class _UserCard extends StatelessWidget {
  final AppUser user;

  // Se llama al pulsar el lápiz (la pantalla decide qué hacer).
  final VoidCallback onEdit;

  const _UserCard({required this.user, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isStudent = user.role == UserRole.student;

    // Tamaño de los botones redondos grandes (lápiz y persona).
    final bigButton = IconButton.styleFrom(
      minimumSize: const Size(56, 56),
    );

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
                        'Clase: ${user.className ?? 'ninguna'}',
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
                    // Editar usuario (HU-40): de momento, cambiar su rol.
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
        Positioned(
          top: 0,
          right: 0,
          child: IconButton.filledTonal(
            tooltip: 'Eliminar a ${user.username}',
            visualDensity: VisualDensity.compact,
            onPressed: () {
              // TODO: eliminar usuario. La API aún no tiene endpoint
              // para borrar usuarios; de momento el botón no hace nada.
            },
            icon: const Icon(Icons.close),
          ),
        ),
        // endregion
      ],
    );
  }
}

// endregion