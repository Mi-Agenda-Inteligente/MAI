import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/activity.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';

class AdminDiningAnnotationsScreen extends StatefulWidget {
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

  bool _loading = true;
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

      final menus = List.from(menusData)
          .whereType()
          .map((e) => Map.from(e))
          .toList()
        ..sort((a, b) => (a['alias']?.toString() ?? '')
            .toLowerCase()
            .compareTo((b['alias']?.toString() ?? '').toLowerCase()));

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
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Error cargando anotaciones de comedor: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar las anotaciones de comedor.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
      final idMenu = m['id_menu']?.toString().trim();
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

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Anotaciones comedor'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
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
              final alias = item['alias']?.toString() ?? 'Alumno';
              final menu = item['id_menu']?.toString().trim();
              final hasMenu = menu != null && menu.isNotEmpty;

              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withAlpha(110),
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