import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../utils/class_utils.dart';
import '../widgets/back_button.dart';

/// Clases de la administradora (solo ella decide quién va a cada clase).
/// Las clases existen en la API (GET/POST /class) y tanto alumnos como
/// profesores pueden estar en varias:
///  - crear una clase = POST /class con su nombre;
///  - añadir o quitar miembros = POST/DELETE /users/{id}/classes/{class_id}.
class ClassesScreen extends StatefulWidget {
  /// Crea la pantalla de gestión de clases.
  const ClassesScreen({super.key});

  @override
  State<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends State<ClassesScreen> {
  // region Estado

  // Alumnos y profesores cargados de la API.
  List<AppUser> _students = [];
  List<AppUser> _teachers = [];

  // Clases de la API, con sus alumnos y profesores repartidos.
  List<SchoolClass> _classes = [];

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _error;

  // Mientras se guardan cambios se bloquean los botones.
  bool _saving = false;

  // Alumnos que todavía no están en ninguna clase.
  int get _withoutClass => _students.where((s) => s.classes.isEmpty).length;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    _load();
  }

  // endregion

  // region Carga de datos

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final session = context.read<Session>();
    try {
      final students = await loadAllStudents(session);
      final teachers = await loadAllTeachers(session);
      final data = await session.api.getClasses();
      if (!mounted) return;
      setState(() {
        _students = students;
        _teachers = teachers;
        _classes = buildClasses(data, students, teachers);
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      // Por ejemplo, una respuesta con un formato inesperado.
      debugPrint('Error al cargar las clases: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar las clases.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // endregion

  // region Acciones

  // Pide el nombre, crea la clase y ofrece elegir sus miembros.
  Future<void> _newClass() async {
    final existing = _classes.map((c) => classKey(c.name)).toSet();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _ClassNameDialog(existing: existing),
    );
    if (name == null || !mounted) return;

    setState(() => _saving = true);
    final session = context.read<Session>();
    try {
      await session.api.createClass(name);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isUnauthorized) {
        session.logout();
        return;
      }
      _showMessage(e.message, error: true);
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;

    // Se recarga: así la clase sale en la lista y se obtiene su id de la API.
    await _load();
    if (!mounted) return;

    final key = classKey(name);
    final created = _classes.where((c) => classKey(c.name) == key).firstOrNull;
    if (created == null) {
      _showMessage(
        'La clase se ha creado, pero no la encuentro en la lista. '
        'Pulsa "Reintentar" o vuelve a entrar en Clases.',
        error: true,
      );
      return;
    }

    await _editMembers(created);
  }

  // Abre el diálogo de miembros (profesores y alumnos) de la clase.
  Future<void> _editMembers(SchoolClass c) async {
    final result = await showDialog<_MembersSelection>(
      context: context,
      builder: (_) => _MembersDialog(
        className: c.name,
        allTeachers: _teachers,
        allStudents: _students,
        initialTeachers: c.teachers.map((t) => t.id).toSet(),
        initialStudents: c.students.map((s) => s.id).toSet(),
      ),
    );
    if (result == null || !mounted) return;
    await _applyMembers(c, result);
  }

  // Guarda los cambios: añade a los nuevos y quita a los desmarcados
  // (tanto profesores como alumnos). Solo se llama a la API por los que cambian.
  Future<void> _applyMembers(SchoolClass c, _MembersSelection selected) async {
    final classId = c.id;
    if (classId == null) {
      _showMessage('No se conoce el identificador de la clase.', error: true);
      return;
    }

    final toAdd = <AppUser>[];
    final toRemove = <AppUser>[];

    for (final t in _teachers) {
      final isIn = inClass(t, c.name);
      final wants = selected.teacherIds.contains(t.id);
      if (wants && !isIn) toAdd.add(t);
      if (!wants && isIn) toRemove.add(t);
    }

    for (final s in _students) {
      final isIn = inClass(s, c.name);
      final wants = selected.studentIds.contains(s.id);
      if (wants && !isIn) toAdd.add(s);
      if (!wants && isIn) toRemove.add(s);
    }

    if (toAdd.isEmpty && toRemove.isEmpty) return;

    setState(() => _saving = true);
    final session = context.read<Session>();
    final api = session.api;

    final failures = <BatchFailure<AppUser>>[];
    try {
      final added = await runBatch<AppUser>(
        toAdd,
        (u) => api.addUserToClass(u.id, classId),
      );
      final removed = await runBatch<AppUser>(
        toRemove,
        (u) => api.removeUserFromClass(u.id, classId),
      );
      failures
        ..addAll(added.failed)
        ..addAll(removed.failed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;

    for (final f in failures) {
      debugPrint(
        'Fallo con ${f.item.username} en la clase ${c.name}: ${f.error}',
      );
    }

    // Si la sesión caducó, se cierra y el router vuelve al login.
    final expired = failures.any(
      (f) =>
          f.error is ApiException && (f.error as ApiException).isUnauthorized,
    );
    if (expired) {
      session.logout();
      return;
    }

    if (failures.isEmpty) {
      _showMessage('Clase guardada correctamente.');
    } else {
      final names = failures.map((f) => f.item.username).join(', ');
      final reason = failures.first.error is ApiException
          ? (failures.first.error as ApiException).message
          : 'Algo no ha ido bien.';
      _showMessage(
        'No se ha podido actualizar a: $names. $reason',
        error: true,
      );
    }
    await _load();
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
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(
          onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Clases'),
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
                    child: Text('Clases', style: text.headlineMedium),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: FilledButton.icon(
                    onPressed: (_loading || _saving) ? null : _newClass,
                    icon: const Icon(Icons.group_add),
                    label: const Text('Nueva clase'),
                  ),
                ),
                if (!_loading && _error == null && _withoutClass > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                      'Alumnos sin clase: $_withoutClass',
                      style: text.bodyLarge,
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

  // Contenido principal: cargando, error, vacío o la lista de clases.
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

    if (_classes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Todavía no hay clases. Pulsa "Nueva clase" para crear la primera.',
          style: theme.textTheme.titleMedium,
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
      itemCount: _classes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final c = _classes[i];
        return _ClassCard(
          schoolClass: c,
          onManage: _saving ? null : () => _editMembers(c),
        );
      },
    );
  }

  // endregion
}

// region Tarjeta de clase

// Una clase del listado: nombre, resumen de profesores y alumnos, y botón
// "Miembros" para gestionar quién está en ella.
class _ClassCard extends StatelessWidget {
  final SchoolClass schoolClass;

  // Si es null, el botón se ve desactivado.
  final VoidCallback? onManage;

  const _ClassCard({required this.schoolClass, required this.onManage});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final studentCount = schoolClass.students.length;
    final teacherCount = schoolClass.teachers.length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Clase: ${schoolClass.name}', style: text.titleMedium),
                const SizedBox(height: 6),
                Text(
                  teacherCount == 0
                      ? 'Sin profesores'
                      : 'Profesores ($teacherCount): ${schoolClass.teachers.map((t) => t.username).join(', ')}',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  studentCount == 0
                      ? 'Sin alumnos'
                      : 'Alumnos ($studentCount): ${schoolClass.students.map((s) => s.username).join(', ')}',
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.tonal(
            onPressed: onManage,
            child: const Text('Miembros'),
          ),
        ],
      ),
    );
  }
}

// endregion

// region Diálogo: nombre de la clase

// Pide el nombre de una clase nueva. No deja nombres vacíos ni repetidos
// (sin fijarse en mayúsculas). Devuelve el nombre.
class _ClassNameDialog extends StatefulWidget {
  // Nombres que ya existen (con classKey).
  final Set<String> existing;

  const _ClassNameDialog({required this.existing});

  @override
  State<_ClassNameDialog> createState() => _ClassNameDialogState();
}

class _ClassNameDialogState extends State<_ClassNameDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(context, _name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nueva clase'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 420,
          child: TextFormField(
            controller: _name,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            decoration: const InputDecoration(labelText: 'Nombre de la clase'),
            validator: (v) {
              final name = (v ?? '').trim();
              if (name.isEmpty) return 'Escribe un nombre.';
              if (name.length > 30) return 'Es demasiado largo.';
              if (widget.existing.contains(classKey(name))) {
                return 'Ya existe una clase con ese nombre.';
              }
              return null;
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Crear')),
      ],
    );
  }
}

// endregion

// region Diálogos: miembros de la clase

// Resultado que devuelve el diálogo principal de miembros al pulsar Guardar.
class _MembersSelection {
  final Set<String> teacherIds;
  final Set<String> studentIds;

  const _MembersSelection({required this.teacherIds, required this.studentIds});
}

// Diálogo principal de miembros: muestra dos zonas (Profesores y Alumnos).
// Al lado de cada título hay un icono de lápiz que abre el selector con
// checkboxes para añadir o quitar usuarios de ese tipo.
class _MembersDialog extends StatefulWidget {
  final String className;
  final List<AppUser> allTeachers;
  final List<AppUser> allStudents;
  final Set<String> initialTeachers;
  final Set<String> initialStudents;

  const _MembersDialog({
    required this.className,
    required this.allTeachers,
    required this.allStudents,
    required this.initialTeachers,
    required this.initialStudents,
  });

  @override
  State<_MembersDialog> createState() => _MembersDialogState();
}

class _MembersDialogState extends State<_MembersDialog> {
  late Set<String> _selectedTeachers = {...widget.initialTeachers};
  late Set<String> _selectedStudents = {...widget.initialStudents};

  List<AppUser> get _currentTeachers => widget.allTeachers
      .where((t) => _selectedTeachers.contains(t.id))
      .toList();

  List<AppUser> get _currentStudents => widget.allStudents
      .where((s) => _selectedStudents.contains(s.id))
      .toList();

  Future<void> _pickTeachers() async {
    final picked = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _PickRoleMembersDialog(
        title: 'Profesores de ${widget.className}',
        emptyMessage: 'No hay profesores.',
        users: widget.allTeachers,
        initial: _selectedTeachers,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedTeachers = picked);
    }
  }

  Future<void> _pickStudents() async {
    final picked = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _PickRoleMembersDialog(
        title: 'Alumnos de ${widget.className}',
        emptyMessage: 'No hay alumnos.',
        users: widget.allStudents,
        initial: _selectedStudents,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedStudents = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teachers = _currentTeachers;
    final students = _currentStudents;

    return AlertDialog(
      title: Text('Miembros de ${widget.className}'),
      content: SizedBox(
        width: 480,
        height: 440,
        child: ListView(
          children: [
            _buildSectionHeader(
              title: 'Profesores',
              tooltip: 'Editar profesores',
              onEdit: _pickTeachers,
            ),
            const SizedBox(height: 4),
            _buildUserList(
              users: teachers,
              emptyText: 'No hay profesores asignados.',
              icon: Icons.school_outlined,
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            _buildSectionHeader(
              title: 'Alumnos',
              tooltip: 'Editar alumnos',
              onEdit: _pickStudents,
            ),
            const SizedBox(height: 4),
            _buildUserList(
              users: students,
              emptyText: 'No hay alumnos asignados.',
              icon: Icons.person_outline,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _MembersSelection(
              teacherIds: _selectedTeachers,
              studentIds: _selectedStudents,
            ),
          ),
          child: const Text('Guardar'),
        ),
      ],
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required String tooltip,
    required VoidCallback onEdit,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: tooltip,
          icon: const Icon(Icons.edit),
          onPressed: onEdit,
        ),
      ],
    );
  }

  Widget _buildUserList({
    required List<AppUser> users,
    required String emptyText,
    required IconData icon,
  }) {
    final theme = Theme.of(context);
    if (users.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(emptyText, style: theme.textTheme.bodyMedium),
      );
    }

    return Column(
      children: [
        for (final u in users)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(icon),
            title: Text(u.username, style: theme.textTheme.bodyLarge),
          ),
      ],
    );
  }
}

// Sub-diálogo con buscador y checkboxes para marcar o desmarcar usuarios de
// un rol (profesores o alumnos). Devuelve los ids marcados al pulsar Guardar.
class _PickRoleMembersDialog extends StatefulWidget {
  final String title;
  final String emptyMessage;
  final List<AppUser> users;
  final Set<String> initial;

  const _PickRoleMembersDialog({
    required this.title,
    required this.emptyMessage,
    required this.users,
    required this.initial,
  });

  @override
  State<_PickRoleMembersDialog> createState() => _PickRoleMembersDialogState();
}

class _PickRoleMembersDialogState extends State<_PickRoleMembersDialog> {
  late final Set<String> _selected = {...widget.initial};
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<AppUser> get _filtered {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return widget.users;
    return widget.users
        .where((u) => u.username.toLowerCase().contains(query))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filteredUsers = _filtered;

    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 480,
        height: 440,
        child: widget.users.isEmpty
            ? Text(widget.emptyMessage, style: theme.textTheme.bodyLarge)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Buscar usuario...',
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
                  const SizedBox(height: 12),
                  Expanded(
                    child: filteredUsers.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              'No hay usuarios que coincidan.',
                              style: theme.textTheme.bodyLarge,
                            ),
                          )
                        : ListView(
                            children: [
                              for (final u in filteredUsers)
                                CheckboxListTile(
                                  value: _selected.contains(u.id),
                                  onChanged: (v) => setState(() {
                                    v == true
                                        ? _selected.add(u.id)
                                        : _selected.remove(u.id);
                                  }),
                                  title: Text(u.username),
                                  subtitle: u.classes.isEmpty
                                      ? null
                                      : Text('Clases: ${u.classes.join(', ')}'),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _selected),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

//endregion
