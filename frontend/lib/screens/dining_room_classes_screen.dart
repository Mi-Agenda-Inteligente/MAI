import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../models/activity.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import '../widgets/complete_activity_dialogs.dart';
import '../widgets/task_pictos.dart';
import '../widgets/ui_pictos.dart';
import 'dining_room_students_screen.dart';

/// Pantalla para asignar los tipos de menú de comedor de los alumnos de cada clase.
class DiningRoomClassesScreen extends StatefulWidget {
  /// Alumno propietario de la actividad de comedor.
  final String studentId;
  /// Actividad de comedor que se está completando.
  final Activity activity;

  /// Crea la pantalla de selección de clases para la actividad de comedor.
  const DiningRoomClassesScreen({
    super.key,
    required this.studentId,
    required this.activity,
  });

  @override
  State<DiningRoomClassesScreen> createState() =>
      _DiningRoomClassesScreenState();
}

class _DiningRoomClassesScreenState extends State<DiningRoomClassesScreen> {
  List _classes = [];
  List _menuTypes = [];

  // Mapa classId -> { studentId -> menuSeleccionado }
  final Map _selectionsByClass = {};

  bool _loading = true;
  bool _saving = false;
  String? _error;

  int _page = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<Session>().api;
      final classesData = await api.getClasses();
      final menusData = await api.getMenuTypes();

      if (!mounted) return;
      final sorted = List.from(classesData)
        ..sort(
          (a, b) => (a['nombre']?.toString() ?? '').toLowerCase().compareTo(
            (b['nombre']?.toString() ?? '').toLowerCase(),
          ),
        );

      setState(() {
        _classes = sorted;
        _menuTypes = menusData.map((e) => e.toString()).toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) context.read<Session>().logout();
    } catch (e) {
      debugPrint('Error cargando clases para comedor: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar las clases del centro.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openClass(Map classItem) async {
    final classId = (classItem['id'] as num).toInt();
    final className = classItem['nombre']?.toString() ?? 'Clase';
    final existing = _selectionsByClass[classId] is Map
        ? Map.from(_selectionsByClass[classId] as Map)
        : {};

    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DiningRoomStudentsScreen(
          classId: classId,
          className: className,
          menuTypes: _menuTypes,
          initialSelections: existing,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _selectionsByClass[classId] = result;
      });
    }
  }

  Future<void> _finishAndSave() async {
    final confirmed = await askStudentToComplete(context);
    if (!confirmed || !mounted) return;

    setState(() => _saving = true);
    final session = context.read<Session>();

    try {
      // Enviar todas las anotaciones de menú recogidas en cada clase.
      for (final classMap in _selectionsByClass.values) {
        if (classMap is! Map) continue;
        for (final entry in classMap.entries) {
          final studentId = entry.key?.toString() ?? '';
          final menuId = entry.value?.toString() ?? '';
          if (studentId.isNotEmpty && menuId.isNotEmpty) {
            await session.api.assignComedorMenu(studentId, menuId);
          }
        }
      }

      // Marcar la tarea de comedor como completada.
      await session.api.setActivityCompletion(
        widget.studentId,
        widget.activity.id,
        done: true,
      );

      var confetti = false;
      try {
        final userData = await session.api.getUser(widget.studentId);
        confetti = personalizationFromApi(userData)[confettiKey] ?? false;
      } catch (_) {}

      if (!mounted) return;
      await showCelebration(context, confetti: confetti);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
      if (e.isUnauthorized) session.logout();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final showText = session.showText;
    final showPictos = session.showPictograms;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(
          onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
        ),
        title: PictoLabel(
          picto: const TaskPicto('Comedor', search: 'comedor'),
          text: 'Comedor',
          pictoSize: 36,
          showText: showText,
          showPictos: showPictos,
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              child: Column(
                children: [
                  Semantics(
                    header: true,
                    child: PictoLabel(
                      picto: const TaskPicto('Clases', search: 'clase'),
                      text: 'Clases del centro',
                      style: text.headlineMedium,
                      pictoSize: 44,
                      showText: showText,
                      showPictos: showPictos,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _buildPagedBody(
                      showText: showText,
                      showPictos: showPictos,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: completedGreen,
                      foregroundColor: Colors.black,
                      minimumSize: const Size.fromHeight(64),
                      textStyle: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onPressed: (_loading || _saving) ? null : _finishAndSave,
                    child: _saving
                        ? const CircularProgressIndicator()
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (showPictos) ...[
                                const Icon(
                                  Icons.check_circle_outline,
                                  size: 32,
                                ),
                                if (showText) const SizedBox(width: 12),
                              ],
                              if (showText || !showPictos)
                                const Text('Guardar'),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPagedBody({required bool showText, required bool showPictos}) {
    final text = Theme.of(context).textTheme;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: text.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _load,
              child: const PictoLabel(
                picto: UiPictos.retry,
                text: 'Reintentar',
              ),
            ),
          ],
        ),
      );
    }

    if (_classes.isEmpty) {
      return Center(
        child: Text(
          'No hay clases registradas.',
          style: text.titleLarge,
          textAlign: TextAlign.center,
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const paginationHeight = 64.0;
        const rowMinHeight = 88.0;
        const gap = 12.0;

        final availableForList = constraints.maxHeight - paginationHeight - 12;
        final perPage = ((availableForList + gap) / (rowMinHeight + gap))
            .floor()
            .clamp(1, 8);
        final totalPages = (_classes.length + perPage - 1) ~/ perPage;
        final currentPage = _page.clamp(0, totalPages - 1);

        if (currentPage != _page) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _page = currentPage);
          });
        }

        final start = currentPage * perPage;
        final end = (start + perPage).clamp(0, _classes.length);
        final pageItems = _classes.sublist(start, end);

        return Column(
          children: [
            Expanded(
              child: Column(
                children: [
                  for (var i = 0; i < pageItems.length; i++) ...[
                    if (i > 0) const SizedBox(height: gap),
                    Expanded(
                      child: _buildClassCard(
                        pageItems[i] as Map,
                        showText: showText,
                        showPictos: showPictos,
                      ),
                    ),
                  ],
                  for (var j = pageItems.length; j < perPage; j++) ...[
                    const SizedBox(height: gap),
                    const Expanded(child: SizedBox.shrink()),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: paginationHeight,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Página anterior',
                    iconSize: 36,
                    constraints: const BoxConstraints(
                      minWidth: 64,
                      minHeight: 56,
                    ),
                    onPressed: currentPage > 0
                        ? () => setState(() => _page = currentPage - 1)
                        : null,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 24),
                  Text(
                    '${currentPage + 1}/$totalPages',
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 24),
                  IconButton.filledTonal(
                    tooltip: 'Página siguiente',
                    iconSize: 36,
                    constraints: const BoxConstraints(
                      minWidth: 64,
                      minHeight: 56,
                    ),
                    onPressed: currentPage < totalPages - 1
                        ? () => setState(() => _page = currentPage + 1)
                        : null,
                    icon: const Icon(Icons.arrow_forward),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildClassCard(
    Map classItem, {
    required bool showText,
    required bool showPictos,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final classId = (classItem['id'] as num).toInt();
    final className = classItem['nombre']?.toString() ?? 'Clase';
    final savedMap = _selectionsByClass[classId];
    final annotatedCount = savedMap is Map ? savedMap.length : 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: annotatedCount > 0
            ? const Color(0xFFFFE082)
            : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          if (showPictos) ...[
            const Icon(Icons.groups_rounded, size: 44, color: Colors.black87),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  className,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (annotatedCount > 0 && showText)
                  Text(
                    '$annotatedCount alumnos anotados',
                    style: text.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: () => _openClass(classItem),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF004D5E),
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: PictoLabel(
              picto: UiPictos.edit,
              text: 'Anotar',
              pictoSize: 30,
              gap: 8,
              showText: showText,
              showPictos: showPictos,
              style: text.titleMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
