import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import '../widgets/complete_activity_dialogs.dart';
import '../widgets/task_pictos.dart';
import '../widgets/ui_pictos.dart';

/// Pantalla para asignar el menú de comedor a cada alumno de una clase.
class DiningRoomStudentsScreen extends StatefulWidget {
  /// Identificador de la clase.
  final int classId;
  /// Nombre visible de la clase.
  final String className;
  /// Tipos de menú disponibles en el centro.
  final List menuTypes;
  /// Selecciones ya realizadas por alumno, indexadas por id.
  final Map initialSelections;

  /// Crea la pantalla de alumnos con sus menús de comedor.
  const DiningRoomStudentsScreen({
    super.key,
    required this.classId,
    required this.className,
    required this.menuTypes,
    required this.initialSelections,
  });

  @override
  State<DiningRoomStudentsScreen> createState() =>
      _DiningRoomStudentsScreenState();
}

class _DiningRoomStudentsScreenState extends State<DiningRoomStudentsScreen> {
  List _students = [];
  late final Map _selections = Map.from(widget.initialSelections);

  bool _loading = true;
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
      final data = await api.getComedorMenus(classId: widget.classId);
      if (!mounted) return;

      final sorted = List.from(data)
        ..sort(
          (a, b) => (a['alias']?.toString() ?? '').toLowerCase().compareTo(
            (b['alias']?.toString() ?? '').toLowerCase(),
          ),
        );

      setState(() => _students = sorted);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) context.read<Session>().logout();
    } catch (e) {
      debugPrint('Error cargando alumnos de la clase: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar los alumnos de esta clase.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _saveAndReturn() {
    Navigator.of(context).pop(_selections);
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
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(widget.className),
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
                    child: Text(
                      widget.className,
                      style: text.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _buildPagedStudents(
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
                    onPressed: _loading ? null : _saveAndReturn,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showPictos) ...[
                          const Icon(Icons.check_circle_outline, size: 32),
                          if (showText) const SizedBox(width: 12),
                        ],
                        if (showText || !showPictos) const Text('Guardar'),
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

  Widget _buildPagedStudents({
    required bool showText,
    required bool showPictos,
  }) {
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

    if (_students.isEmpty) {
      return Center(
        child: Text(
          'Esta clase no tiene alumnos asignados.',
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
        final totalPages = (_students.length + perPage - 1) ~/ perPage;
        final currentPage = _page.clamp(0, totalPages - 1);

        if (currentPage != _page) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _page = currentPage);
          });
        }

        final start = currentPage * perPage;
        final end = (start + perPage).clamp(0, _students.length);
        final pageItems = _students.sublist(start, end);

        return Column(
          children: [
            Expanded(
              child: Column(
                children: [
                  for (var i = 0; i < pageItems.length; i++) ...[
                    if (i > 0) const SizedBox(height: gap),
                    Expanded(
                      child: _buildStudentRow(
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

  Widget _buildStudentRow(
    Map student, {
    required bool showText,
    required bool showPictos,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final studentId = student['id_alum']?.toString() ?? '';
    final username = student['alias']?.toString() ?? 'Alumno';
    final selectedMenu = _selections[studentId]?.toString();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(
        color: selectedMenu != null
            ? const Color(0xFFFFE082)
            : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          if (showPictos) ...[
            const TaskPictoImage(TaskPicto('Alumno', search: 'niño'), size: 40),
            const SizedBox(width: 12),
          ],
          Expanded(
            flex: 3,
            child: Text(
              username,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outline, width: 1.5),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: widget.menuTypes.contains(selectedMenu)
                      ? selectedMenu
                      : null,
                  isExpanded: true,
                  itemHeight: 56,
                  hint: PictoLabel(
                    picto: const TaskPicto('Comer', search: 'comer'),
                    text: 'Elegir menú',
                    pictoSize: 32,
                    gap: 8,
                    showText: showText,
                    showPictos: showPictos,
                    style: text.titleMedium,
                  ),
                  style: text.titleMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                  items: [
                    for (final m in widget.menuTypes)
                      if (m.toString().trim().toLowerCase() == 'no come')
                        DropdownMenuItem<String>(
                          value: m.toString(),
                          child: PictoLabel(
                            picto: UiPictos.nothing,
                            text: m.toString(),
                            pictoSize: 32,
                            gap: 8,
                            showText: showText,
                            showPictos: showPictos,
                          ),
                        )
                      else
                        DropdownMenuItem<String>(
                          value: m.toString(),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.local_dining,
                                color: scheme.primary,
                                size: 28,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  m.toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                  onChanged: (value) {
                    setState(() {
                      if (value == null) {
                        _selections.remove(studentId);
                      } else {
                        _selections[studentId] = value;
                      }
                    });
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
