import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/activity.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import '../widgets/complete_activity_dialogs.dart';

/// Pantalla de administración para anotar el tipo de menú de comedor de cada alumno.
class AdminDiningAnnotationsScreen extends StatefulWidget {
  /// Crea la pantalla de anotaciones de comedor.
  const AdminDiningAnnotationsScreen({super.key});

  @override
  State<AdminDiningAnnotationsScreen> createState() =>
      _AdminDiningAnnotationsScreenState();
}

class _AdminDiningAnnotationsScreenState
    extends State<AdminDiningAnnotationsScreen> {
  final _search = TextEditingController();

  List _menus = [];
  List _menuTypes = [];
  String? _lastAnnotationText;

  // Cambios pendientes por id_alum (valor null = desasignado / sin menú).
  final Map _pendingChanges = {};

  // Alumno cuya fila tiene ahora mismo abierto el desplegable de edición.
  String? _editingStudentId;

  bool _loading = true;
  bool _saving = false;
  String? _error;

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

    final session = context.read<Session>();

    try {
      final api = session.api;

      // 1. Menús de todos los alumnos y tipos de menú disponibles.
      final menusData = await api.getComedorMenus();
      final typesData = await api.getMenuTypes();

      final menus =
          List.from(menusData).whereType().map((e) => Map.from(e)).toList()
            ..sort(
              (a, b) => (a['alias']?.toString() ?? '').toLowerCase().compareTo(
                (b['alias']?.toString() ?? '').toLowerCase(),
              ),
            );

      final menuTypes = typesData.map((e) => e.toString()).toList();

      // 2. Buscar la última tarea de comedor completada usando los datos existentes.
      String? lastText;
      try {
        final usersData = await api.getUsers(role: 'Alumno');
        final students = usersData.map(AppUser.fromJson).toList();

        Activity? latestAct;
        AppUser? latestStudent;

        for (final student in students) {
          final actsData = await api.getActivities(student.id);
          for (final raw in actsData) {
            final act = Activity.fromJson(raw);
            final isComedor =
                (raw['tipo']?.toString().toLowerCase() == 'comedor') ||
                (act.isCenterTask &&
                    act.title.toLowerCase().trim() == 'comedor');

            if (act.done && isComedor) {
              if (latestAct == null || act.compareTo(latestAct) > 0) {
                latestAct = act;
                latestStudent = student;
              }
            }
          }
        }

        if (latestAct != null && latestStudent != null) {
          lastText =
              'Última anotación realizada por "${latestStudent.username}" '
              'el día ${latestAct.dateLabel} a las ${latestAct.timeRange}.';
        }
      } catch (e) {
        debugPrint('No se pudo determinar la última anotación: $e');
      }

      if (!mounted) return;
      setState(() {
        _menus = menus;
        _menuTypes = menuTypes;
        _lastAnnotationText = lastText;
        _pendingChanges.clear();
        _editingStudentId = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Error cargando anotaciones de comedor: $e');
      if (!mounted) return;
      setState(
        () => _error = 'No he podido cargar las anotaciones de comedor.',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveChanges() async {
    if (_pendingChanges.isEmpty || _saving) return;

    setState(() => _saving = true);
    final session = context.read<Session>();

    try {
      final entries = _pendingChanges.entries.toList();
      for (final entry in entries) {
        final studentId = entry.key.toString();
        final menuId = entry.value?.toString() ?? '';
        await session.api.assignComedorMenu(studentId, menuId);
      }

      if (!mounted) return;
      setState(() {
        _pendingChanges.clear();
        _editingStudentId = null;
      });
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Asignaciones de comedor guardadas.')),
        );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Error guardando asignaciones de comedor: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('No se pudieron guardar los cambios.'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _effectiveMenuFor(Map item) {
    final studentId = item['id_alum']?.toString() ?? '';
    if (_pendingChanges.containsKey(studentId)) {
      return _pendingChanges[studentId]?.toString();
    }
    final raw = item['id_menu']?.toString().trim();
    return (raw == null || raw.isEmpty) ? null : raw;
  }

  List get _filtered {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return _menus;
    return _menus.where((m) {
      final alias = (m['alias']?.toString() ?? '').toLowerCase();
      return alias.contains(query);
    }).toList();
  }

  Map _countsByMenu() {
    final counts = {};
    for (final t in _menuTypes) {
      counts[t.toString()] = 0;
    }
    var sinMenu = 0;

    for (final m in _menus) {
      final idMenu = _effectiveMenuFor(m as Map);
      if (idMenu == null || idMenu.isEmpty) {
        sinMenu++;
      } else {
        counts[idMenu] = ((counts[idMenu] as int?) ?? 0) + 1;
      }
    }

    counts['Sin menú'] = sinMenu;
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    final hasChanges = _pendingChanges.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Anotaciones comedor'),
        actions: [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: completedGreen,
              foregroundColor: Colors.black,
            ),
            onPressed: (_loading || _saving || !hasChanges)
                ? null
                : _saveChanges,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.black,
                    ),
                  )
                : const Icon(Icons.save_outlined),
            label: const Text('Guardar'),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: (_loading || _saving) ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: _buildBody(scheme, text),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ColorScheme scheme, TextTheme text) {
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

    final counts = _countsByMenu();
    final students = _filtered;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer.withAlpha(140),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: scheme.onSecondaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _lastAnnotationText ??
                        'Todavía no hay anotaciones de comedor completadas.',
                    style: text.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Contadores por tipo de menú
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in counts.entries)
                Chip(
                  avatar: CircleAvatar(
                    backgroundColor: entry.key == 'Sin menú'
                        ? scheme.outlineVariant
                        : scheme.primary,
                    child: Text(
                      '${entry.value}',
                      style: text.labelSmall?.copyWith(
                        color: entry.key == 'Sin menú'
                            ? scheme.onSurface
                            : scheme.onPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  label: Text(entry.key.toString()),
                ),
            ],
          ),
        ),

        // Buscador
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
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

        // Lista de alumnos con su menú asignado
        Expanded(
          child: students.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'No hay alumnos que coincidan.',
                    style: text.titleMedium,
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
                  itemCount: students.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final item = students[i] as Map;
                    final studentId = item['id_alum']?.toString() ?? '';
                    final alias = item['alias']?.toString() ?? 'Alumno';
                    final originalRaw = item['id_menu']?.toString().trim();
                    final originalMenu =
                        (originalRaw == null || originalRaw.isEmpty)
                        ? null
                        : originalRaw;
                    final menu = _effectiveMenuFor(item);
                    final hasMenu = menu != null && menu.isNotEmpty;
                    final isEditing = _editingStudentId == studentId;
                    final isModified = _pendingChanges.containsKey(studentId);

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: isModified
                            ? const Color(0xFFFFE082)
                            : scheme.primaryContainer.withAlpha(110),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.person_outline,
                            color: scheme.primary,
                            size: 26,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              alias,
                              style: text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          if (isEditing)
                            Container(
                              width: 210,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: scheme.outline,
                                  width: 1.5,
                                ),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String?>(
                                  value: _menuTypes.contains(menu)
                                      ? menu
                                      : null,
                                  isExpanded: true,
                                  hint: const Text('Elegir menú'),
                                  items: [
                                    const DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text('Sin menú'),
                                    ),
                                    for (final m in _menuTypes)
                                      DropdownMenuItem<String?>(
                                        value: m.toString(),
                                        child: Text(m.toString()),
                                      ),
                                  ],
                                  onChanged: (value) {
                                    setState(() {
                                      if (value == originalMenu) {
                                        _pendingChanges.remove(studentId);
                                      } else {
                                        _pendingChanges[studentId] = value;
                                      }
                                      _editingStudentId = null;
                                    });
                                  },
                                ),
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: hasMenu
                                    ? scheme.primary
                                    : scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                hasMenu ? menu : 'Sin menú',
                                style: text.labelLarge?.copyWith(
                                  color: hasMenu
                                      ? scheme.onPrimary
                                      : scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: isEditing
                                ? 'Cerrar edición'
                                : 'Modificar menú de $alias',
                            onPressed: _saving
                                ? null
                                : () {
                                    setState(() {
                                      _editingStudentId = isEditing
                                          ? null
                                          : studentId;
                                    });
                                  },
                            icon: Icon(
                              isEditing ? Icons.close : Icons.edit_outlined,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
