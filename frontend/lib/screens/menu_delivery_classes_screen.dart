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
import 'menu_delivery_students_screen.dart';

/// Pantalla para marcar la entrega del menú de cada alumno en las clases.
class MenuDeliveryClassesScreen extends StatefulWidget {
  /// Alumno propietario de la actividad de reparto.
  final String studentId;
  /// Actividad de reparto de menú que se está completando.
  final Activity activity;

  /// Crea la pantalla de clases para la entrega de menús.
  const MenuDeliveryClassesScreen({
    super.key,
    required this.studentId,
    required this.activity,
  });

  @override
  State<MenuDeliveryClassesScreen> createState() =>
      _MenuDeliveryClassesScreenState();
}

class _MenuDeliveryClassesScreenState extends State<MenuDeliveryClassesScreen> {
  List _classes = [];
  final Map _selectionsByClass = {};
  final Set _visitedClasses = {};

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
      final data = await api.getClasses();
      if (!mounted) return;

      final sorted = List.from(data)
        ..sort(
          (a, b) => (a['nombre']?.toString() ?? '').toLowerCase().compareTo(
            (b['nombre']?.toString() ?? '').toLowerCase(),
          ),
        );

      setState(() => _classes = sorted);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) context.read<Session>().logout();
    } catch (e) {
      debugPrint('Error cargando clases para reparto de menús: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar las clases.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openClass(Map classItem) async {
    final classId = (classItem['id'] as num?)?.toInt();
    final className = classItem['nombre']?.toString() ?? 'Clase';
    if (classId == null) return;

    final initial = _selectionsByClass[classId] is Map
        ? Map.from(_selectionsByClass[classId] as Map)
        : {};

    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MenuDeliveryStudentsScreen(
          classId: classId,
          className: className,
          initialSelections: initial,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _selectionsByClass[classId] = result;
        _visitedClasses.add(classId);
      });
    }
  }

  Future<void> _finishAndSave() async {
    final confirmed = await askStudentToComplete(context);
    if (!confirmed || !mounted) return;

    setState(() => _saving = true);
    final session = context.read<Session>();

    try {
      for (final classMap in _selectionsByClass.values) {
        if (classMap is! Map) continue;
        for (final entry in classMap.entries) {
          final studentId = entry.key?.toString() ?? '';
          final delivered = entry.value == true;
          if (studentId.isNotEmpty) {
            await session.api.setDeliveredMenu(studentId, delivered);
          }
        }
      }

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
        title: const Text('Repartir menú mensual'),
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
                      picto: const TaskPicto('Clases', search: 'aula'),
                      text: 'Clases del centro',
                      pictoSize: 40,
                      gap: 12,
                      showText: showText,
                      showPictos: showPictos,
                      style: text.headlineMedium,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _buildPagedClasses(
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
                        ? const SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: Colors.black,
                            ),
                          )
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

  Widget _buildPagedClasses({
    required bool showText,
    required bool showPictos,
  }) {
    final scheme = Theme.of(context).colorScheme;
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
          'No hay clases disponibles.',
          style: text.titleLarge,
          textAlign: TextAlign.center,
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const paginationHeight = 64.0;
        const gap = 12.0;
        const perPage = 2;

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
                      child: Builder(
                        builder: (context) {
                          final item = pageItems[i] as Map;
                          final cid = (item['id'] as num?)?.toInt();
                          final cname = item['nombre']?.toString() ?? 'Clase';
                          final visited =
                              cid != null && _visitedClasses.contains(cid);

                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: visited
                                  ? const Color(0xFFFFE082)
                                  : scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              children: [
                                if (showPictos) ...[
                                  const Icon(
                                    Icons.groups_rounded,
                                    size: 44,
                                    color: Colors.black87,
                                  ),
                                  const SizedBox(width: 14),
                                ],
                                Expanded(
                                  child: Text(
                                    cname,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                FilledButton(
                                  onPressed: () => _openClass(item),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF004D5E),
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 56),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                    ),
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
                        },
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
}
