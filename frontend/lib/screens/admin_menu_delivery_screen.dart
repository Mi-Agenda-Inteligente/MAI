import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/activity.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';

/// Pantalla de administración para consultar y anotar la entrega de menús.
class AdminMenuDeliveryScreen extends StatefulWidget {
  /// Crea la pantalla de entregas de menú.
  const AdminMenuDeliveryScreen({super.key});

  @override
  State<AdminMenuDeliveryScreen> createState() =>
      _AdminMenuDeliveryScreenState();
}

class _AdminMenuDeliveryScreenState extends State<AdminMenuDeliveryScreen> {
  final _search = TextEditingController();

  List _deliveries = [];
  String? _lastDeliveryText;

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

      // 1. Estado de entrega de menús de todos los alumnos.
      final data = await api.getDeliveredMenus();
      final deliveries =
          List.from(data).whereType().map((e) => Map.from(e)).toList()..sort(
            (a, b) => (a['alias']?.toString() ?? '').toLowerCase().compareTo(
              (b['alias']?.toString() ?? '').toLowerCase(),
            ),
          );

      // 2. Buscar la última tarea de reparto de menú completada.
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
            final titleLower = act.title.toLowerCase().trim();
            final isMenu =
                (raw['tipo']?.toString().toLowerCase() == 'menu') ||
                (act.isCenterTask && titleLower == 'repartir menú mensual');

            if (act.done && isMenu) {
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
        debugPrint('No se pudo determinar la última entrega: $e');
      }

      if (!mounted) return;
      setState(() {
        _deliveries = deliveries;
        _lastDeliveryText = lastText;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Error cargando reparto de menús: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar el reparto de menús.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List get _filtered {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return _deliveries;
    return _deliveries.where((m) {
      final alias = (m['alias']?.toString() ?? '').toLowerCase();
      return alias.contains(query);
    }).toList();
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
        title: const Text('Reparto menús'),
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

    var repartidos = 0;
    var noRepartidos = 0;
    for (final d in _deliveries) {
      if ((d as Map)['entregado'] == true) {
        repartidos++;
      } else {
        noRepartidos++;
      }
    }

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
                    _lastDeliveryText ??
                        'Todavía no hay entregas de menús completadas.',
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

        // Contadores
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                avatar: CircleAvatar(
                  backgroundColor: scheme.primary,
                  child: Text(
                    '$repartidos',
                    style: text.labelSmall?.copyWith(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                label: const Text('Repartido'),
              ),
              Chip(
                avatar: CircleAvatar(
                  backgroundColor: scheme.outlineVariant,
                  child: Text(
                    '$noRepartidos',
                    style: text.labelSmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                label: const Text('No repartido'),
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

        // Lista de alumnos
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
                    final delivered = item['entregado'] == true;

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
                              color: delivered
                                  ? scheme.primary
                                  : scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              delivered ? 'Repartido' : 'No repartido',
                              style: text.labelLarge?.copyWith(
                                color: delivered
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
