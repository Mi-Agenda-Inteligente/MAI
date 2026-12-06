import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../utils/class_utils.dart';
import '../widgets/back_button.dart';

// Clases para el profesor y la administradora.
// Una clase es el texto `class` que comparten varios alumnos (la API no tiene
// clases como tal), así que:
//  - crear una clase = poner ese nombre a los alumnos que se elijan;
//  - quitar a un alumno = dejar su clase vacía;
//  - una clase sin alumnos deja de existir.
// El profesor ve y gestiona solo a sus alumnos; la administradora, a todos.
class ClassesScreen extends StatefulWidget {
  const ClassesScreen({super.key});

  @override
  State<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends State<ClassesScreen> {
  // region Estado

  // Alumnos cargados de la API.
  List<AppUser> _students = [];

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _error;

  // Mientras se guardan cambios se bloquean los botones.
  bool _saving = false;

  // Clases que salen de los alumnos cargados.
  List<SchoolClass> get _classes => groupClasses(_students);

  // Alumnos que todavía no están en ninguna clase.
  int get _withoutClass =>
      _students.where((s) => classKey(s.className).isEmpty).length;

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
      if (!mounted) return;
      setState(() => _students = students);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // endregion

  // region Acciones

  // Pide el nombre de la clase nueva y luego los alumnos que van en ella.
  Future<void> _newClass() async {
    final existing = _classes.map((c) => classKey(c.name)).toSet();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _ClassNameDialog(existing: existing),
    );
    if (name == null || !mounted) return;
    await _editMembers(name, const {}, requireOne: true);
  }

  // Abre la lista de alumnos para elegir quién está en la clase `name`.
  // `current` son los ids de los que ya están.
  Future<void> _editMembers(
      String name,
      Set<String> current, {
        bool requireOne = false,
      }) async {
    final selected = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _MembersDialog(
        className: name,
        students: _students,
        initial: current,
        requireOne: requireOne,
      ),
    );
    if (selected == null || !mounted) return;
    await _applyMembers(name, selected);
  }

  // Guarda los cambios: a los que se añaden se les pone la clase y a los que
  // se quitan se les deja vacía. Solo se llama a la API por los que cambian.
  Future<void> _applyMembers(String name, Set<String> selected) async {
    final key = classKey(name);
    final toSet = <AppUser>[];
    final toClear = <AppUser>[];

    for (final s in _students) {
      final inClass = classKey(s.className) == key;
      final wants = selected.contains(s.id);
      if (wants && !inClass) toSet.add(s);
      if (!wants && inClass) toClear.add(s);
    }
    if (toSet.isEmpty && toClear.isEmpty) return;

    setState(() => _saving = true);
    final session = context.read<Session>();
    final api = session.api;

    final failures = <BatchFailure<AppUser>>[];
    try {
      final added = await runBatch<AppUser>(
        toSet,
            (s) => api.updateUser(s.id, className: name),
      );
      // Una clase vacía ('') es como se quita a un alumno de su clase.
      final removed = await runBatch<AppUser>(
        toClear,
            (s) => api.updateUser(s.id, className: ''),
      );
      failures
        ..addAll(added.failed)
        ..addAll(removed.failed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;

    // Si la sesión caducó, se cierra y el router vuelve al login.
    final expired = failures.any(
          (f) => f.error is ApiException && (f.error as ApiException).isUnauthorized,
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
      _showMessage('No se ha podido actualizar a: $names. $reason', error: true);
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
                    child: Text('Tus clases', style: text.headlineMedium),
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

    final classes = _classes;
    if (classes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          _students.isEmpty
              ? 'Todavía no hay alumnos. Crea alumnos para poder agruparlos.'
              : 'Todavía no hay clases. Pulsa "Nueva clase" y elige sus alumnos.',
          style: theme.textTheme.titleMedium,
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
      itemCount: classes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final c = classes[i];
        return _ClassCard(
          schoolClass: c,
          onManage: _saving
              ? null
              : () => _editMembers(c.name, c.students.map((s) => s.id).toSet()),
        );
      },
    );
  }

// endregion
}

// region Tarjeta de clase

// Una clase del listado: nombre, número de alumnos y sus nombres, y botón
// para cambiar quién está en ella.
class _ClassCard extends StatelessWidget {
  final SchoolClass schoolClass;

  // Si es null, el botón se ve desactivado.
  final VoidCallback? onManage;

  const _ClassCard({required this.schoolClass, required this.onManage});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final count = schoolClass.students.length;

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
                const SizedBox(height: 4),
                Text(
                  count == 1 ? '1 alumno' : '$count alumnos',
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  schoolClass.students.map((s) => s.username).join(', '),
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.tonal(
            onPressed: onManage,
            child: const Text('Alumnos'),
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
        FilledButton(onPressed: _submit, child: const Text('Siguiente')),
      ],
    );
  }
}

// endregion

// region Diálogo: alumnos de la clase

// Lista de alumnos con casillas para elegir quién está en la clase.
// Devuelve los ids de los marcados. Con `requireOne` (clase nueva) hay que
// marcar al menos uno, porque una clase sin alumnos no existe.
class _MembersDialog extends StatefulWidget {
  final String className;
  final List<AppUser> students;
  final Set<String> initial;
  final bool requireOne;

  const _MembersDialog({
    required this.className,
    required this.students,
    required this.initial,
    required this.requireOne,
  });

  @override
  State<_MembersDialog> createState() => _MembersDialogState();
}

class _MembersDialogState extends State<_MembersDialog> {
  late final Set<String> _selected = {...widget.initial};
  bool _showError = false;

  void _save() {
    if (widget.requireOne && _selected.isEmpty) {
      setState(() => _showError = true);
      return;
    }
    Navigator.pop(context, _selected);
  }

  // Aviso si el alumno ya está en otra clase (al marcarlo se movería).
  Widget? _noteFor(AppUser s) {
    final other = s.className;
    if (other == null || classKey(other) == classKey(widget.className)) {
      return null;
    }
    return Text('Ahora está en la clase $other (pasaría a esta)');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text('Alumnos de ${widget.className}'),
      content: SizedBox(
        width: 480,
        height: 420,
        child: widget.students.isEmpty
            ? Text('No hay alumnos.', style: theme.textTheme.bodyLarge)
            : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_showError) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  'Elige al menos un alumno.',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Expanded(
              child: ListView(
                children: [
                  for (final s in widget.students)
                    CheckboxListTile(
                      value: _selected.contains(s.id),
                      onChanged: (v) => setState(() {
                        _showError = false;
                        v == true
                            ? _selected.add(s.id)
                            : _selected.remove(s.id);
                      }),
                      title: Text(s.username),
                      subtitle: _noteFor(s),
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
        FilledButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}

// endregion
