import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../models/activity.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import '../widgets/complete_activity_dialogs.dart';
import '../widgets/discard_activity_dialogs.dart';
import '../widgets/mascot.dart';
import '../widgets/task_pictos.dart';
import 'activity_form_screen.dart';

class AgendaScreen extends StatefulWidget {
  final bool week;
  final bool adding;
  final String? studentId;
  final String? studentName;

  const AgendaScreen({
    super.key,
    this.week = false,
    this.adding = false,
    this.studentId,
    this.studentName,
  });

  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

const _slotMinutes = 30;
const _slotsPerDay = 48;
const _minSlotHeight = 100.0;

// Ancho máximo del contenido centrado (para calcular el hueco de la esquina).
const _contentMaxWidth = 720.0;

// Parte de una actividad que cae dentro del día que se está viendo. Una
// actividad de varios días tiene un trozo en cada uno.
class _Segment {
  final Activity activity;
  final int start;
  final int end;
  int column = 0;

  _Segment(this.activity, this.start, this.end);
}

class _AgendaScreenState extends State<AgendaScreen>
    with WidgetsBindingObserver {
  List<Activity> _activities = [];
  bool _loading = true;
  String? _error;

  late bool _weekMode;
  bool get _week => _tutorView ? _weekMode : widget.week;
  bool get _tutorView => widget.studentId != null;
  bool _tutorAdding = false;

  bool get _adding => _tutorView
      ? _tutorAdding
      : (widget.adding && context.read<Session>().isCapable);

  late DateTime _day;
  int _firstSlot = 0;
  int _visible = 3;

  String? get _studentId =>
      widget.studentId ?? context.read<Session>().user?.id;

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  DateTime get _shownDay => _week ? _day : _today;

  int get _nowSlot {
    final now = DateTime.now();
    return (now.hour * 60 + now.minute) ~/ _slotMinutes;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _weekMode = widget.week;
    _day = _today;
    _firstSlot = _nowSlot;
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
      _load();
    }
  }

  // Pide las actividades individuales (GET /alum/{id}/act) y las tareas de
  // las clases del alumno (GET /class/{id}/act).
  Future<void> _load() async {
    final id = _studentId;
    if (id == null) {
      setState(() {
        _loading = false;
        _error = 'No se ha podido saber de quién son las actividades.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final session = context.read<Session>();
    final api = session.api;

    try {
      // 1. Actividades individuales del alumno.
      final data = await api.getActivities(id);
      final byId = <int, Activity>{};
      for (final item in data) {
        final act = Activity.fromJson(item);
        byId[act.id] = act;
      }

      // 2. Tareas de las clases a las que pertenece el alumno.
      try {
        final classIds = <int>{};

        if (!_tutorView) {
          // GET /users/{id} devuelve `classes`: lista de NOMBRES de sus clases.
          final userData = await api.getUser(id);
          final rawClasses = userData['classes'] ?? userData['clases'];
          final classNames = rawClasses is List
              ? rawClasses.map((e) => e.toString().trim()).toSet()
              : <String>{};

          if (classNames.isNotEmpty) {
            try {
              // Cruzamos los nombres con GET /class -> [{ id, nombre }].
              final allClasses = await api.getClasses();
              for (final c in allClasses) {
                final cid = (c['id'] as num?)?.toInt();
                final cname = c['nombre']?.toString().trim();
                if (cid != null && cname != null && classNames.contains(cname)) {
                  classIds.add(cid);
                }
              }
            } on ApiException catch (e) {
              // Si GET /class da 403 al alumno, buscamos los IDs de clase
              // probando GET /class/{cid}/act (que devuelve 200 solo en sus clases
              // y 403/404 en el resto).
              if (e.statusCode == 403) {
                for (var cid = 1; cid <= 30 && classIds.length < classNames.length; cid++) {
                  try {
                    final rawClassActs = await api.getClassActivities(cid);
                    classIds.add(cid);
                    for (final item in rawClassActs) {
                      final act = Activity.fromJson(item as Map<String, dynamic>)
                          .copyWith(classId: cid);
                      byId.putIfAbsent(act.id, () => act);
                    }
                  } catch (_) {
                    // Clase inexistente o sin permiso: seguimos probando.
                  }
                }
                // Ya hemos cargado las actividades en el bucle anterior.
                classIds.clear();
              }
            }
          }
        } else {
          // Vista de profesor: buscamos en qué clases está matriculado el alumno.
          final allClasses = await api.getClasses();
          for (final c in allClasses) {
            final classId = (c['id'] as num?)?.toInt();
            if (classId == null) continue;

            var belongs = false;
            final rawStudents = c['alumnos'] ?? c['students'];
            if (rawStudents is List) {
              belongs = rawStudents.any((s) {
                if (s is Map) {
                  return (s['id'] ?? s['id_alumno'])?.toString() == id;
                }
                return s.toString() == id;
              });
            }

            if (!belongs) {
              try {
                final students = await api.getClassStudents(classId);
                belongs = students.any((s) {
                  if (s is Map) {
                    return (s['id'] ?? s['id_alumno'])?.toString() == id;
                  }
                  return s.toString() == id;
                });
              } catch (_) {}
            }

            if (belongs) classIds.add(classId);
          }
        }

        // Pedimos GET /class/{id}/act para cada clase del alumno y las marcamos
        // con classId para que muestren la etiqueta verde "Tarea de clase".
        for (final classId in classIds) {
          final rawClassActs = await api.getClassActivities(classId);
          for (final item in rawClassActs) {
            final act = Activity.fromJson(item as Map<String, dynamic>)
                .copyWith(classId: classId);
            byId.putIfAbsent(act.id, () => act);
          }
        }
      } catch (e) {
        debugPrint('Error cargando tareas de clase: $e');
      }

      if (!mounted) return;
      setState(() => _activities = byId.values.toList());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No he podido leer las actividades.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  DateTime _at(DateTime date, String hhmm) {
    final parts = hhmm.split(':');
    return DateTime(
      date.year,
      date.month,
      date.day,
      int.tryParse(parts[0]) ?? 0,
      parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
    );
  }

  List<_Segment> _segmentsFor(DateTime day) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = DateTime(day.year, day.month, day.day + 1);
    final result = <_Segment>[];

    for (final a in _activities) {
      if (a.done) continue;
      final start = _at(a.startDate, a.start);
      var end = _at(a.endDate, a.end);
      if (!end.isAfter(start)) {
        end = start.add(const Duration(minutes: _slotMinutes));
      }
      if (!start.isBefore(dayEnd) || !end.isAfter(dayStart)) continue;

      final s = start.isBefore(dayStart)
          ? 0
          : start.difference(dayStart).inMinutes;
      final e = end.isAfter(dayEnd) ? 1440 : end.difference(dayStart).inMinutes;
      result.add(_Segment(a, s, e));
    }

    result.sort((x, y) {
      final byStart = x.start.compareTo(y.start);
      return byStart != 0 ? byStart : x.activity.id.compareTo(y.activity.id);
    });
    final columnEnds = <int>[];
    for (final seg in result) {
      var col = columnEnds.indexWhere((end) => end <= seg.start);
      if (col == -1) {
        columnEnds.add(seg.end);
        col = columnEnds.length - 1;
      } else {
        columnEnds[col] = seg.end;
      }
      seg.column = col;
    }
    return result;
  }

  bool _slotTaken(List<_Segment> segments, int slotStart) {
    final slotEnd = slotStart + _slotMinutes;
    return segments.any((s) => s.end > slotStart && s.start < slotEnd);
  }

  void _goAdd() => context.go(_week ? '/week?mode=add' : '/agenda?mode=add');

  void _exitAdd() {
    if (_tutorView) {
      setState(() => _tutorAdding = false);
      return;
    }
    context.go(_week ? '/week' : '/agenda');
  }

  void _enterTutorAdd() => setState(() => _tutorAdding = true);

  void _setTutorWeek(bool week) => setState(() {
    _weekMode = week;
    if (week) _day = _today;
  });

  void _moveDay(int delta) => setState(
        () => _day = DateTime(_day.year, _day.month, _day.day + delta),
  );

  void _page(int direction) => setState(() {
    _firstSlot = (_firstSlot + direction).clamp(0, _slotsPerDay - _visible);
  });

  Future<void> _addAt(int slot) async {
    final id = _studentId;
    if (id == null) return;
    final day = _shownDay;
    final startMin = slot * _slotMinutes;
    final start = DateTime(
      day.year,
      day.month,
      day.day,
      startMin ~/ 60,
      startMin % 60,
    );
    final end = DateTime(
      day.year,
      day.month,
      day.day,
      startMin ~/ 60,
      startMin % 60 + _slotMinutes,
    );
    final saved = await context.push<bool>(
      '/activities/form',
      extra: ActivityFormArgs(
        studentId: id,
        slot: DateTimeRange(start: start, end: end),
        simple: !_tutorView,
        tutor: _tutorView,
      ),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _markDone(Activity activity) async {
    final confirmed = await askStudentToComplete(context);
    if (!confirmed || !mounted) return;

    final studentId = _studentId;
    if (studentId == null) return;
    final session = context.read<Session>();
    final confettiFuture = _confettiEnabled(session, studentId);

    try {
      final data = await session.api.setActivityCompletion(
        studentId,
        activity.id,
        done: true,
      );
      if (!mounted) return;
      setState(() {
        final i = _activities.indexWhere((a) => a.id == activity.id);
        if (i != -1) {
          _activities[i] = _activities[i].copyWith(
            done: data['completa'] == true,
          );
        }
      });

      final confetti = await confettiFuture;
      if (!mounted) return;
      await showCelebration(context, confetti: confetti);
    } on ApiException catch (e) {
      _showError(e, session);
    }
  }

  Future<bool> _confettiEnabled(Session session, String studentId) async {
    try {
      final data = await session.api.getUser(studentId);
      return personalizationFromApi(data)[confettiKey] ?? false;
    } catch (e) {
      debugPrint('No he podido leer la opción de confeti: $e');
      return false;
    }
  }

  Future<void> _editActivity(Activity activity) async {
    final id = _studentId;
    if (id == null) return;
    final saved = await context.push<bool>(
      '/activities/form',
      extra: ActivityFormArgs(
        studentId: id,
        activity: activity,
        simple: !_tutorView,
        tutor: _tutorView,
      ),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _discard(Activity activity) async {
    final ok = await askStudentToDiscard(context);
    if (!ok || !mounted) return;

    final studentId = _studentId;
    if (studentId == null) return;
    final session = context.read<Session>();

    try {
      await session.api.deleteActivity(studentId, activity.id);
      if (!mounted) return;
      setState(() => _activities.removeWhere((a) => a.id == activity.id));

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF5350),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            duration: const Duration(seconds: 4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Colors.black, width: 2),
            ),
            content: Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  const Icon(Icons.delete_rounded, color: Colors.black, size: 36),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      'Actividad eliminada',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Colors.black,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    } on ApiException catch (e) {
      _showError(e, session);
    }
  }

  void _showError(ApiException e, Session session) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Semantics(liveRegion: true, child: Text(e.message))),
      );
    if (e.isUnauthorized) session.logout();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final showText = _tutorView ? true : session.showText;
    final showPictos = _tutorView ? true : session.showPictograms;
    final buttons = _buildButtons(showText: showText, showPictos: showPictos);

    return PopScope(
      canPop: !_adding,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exitAdd();
      },
      child: Scaffold(
        appBar: _tutorView
            ? AppBar(
          leadingWidth: AppBackButton.width,
          leading: AppBackButton(onPressed: () => context.go('/tutor')),
        )
            : null,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, screen) {
              // Hueco libre a cada lado del contenido centrado.
              final sideSpace = (screen.maxWidth - _contentMaxWidth) / 2;
              final showMascot = !_tutorView;
              // Si hay sitio, la mascota va en la esquina de la ventana.
              final roomy = showMascot && sideSpace >= 100;
              final cornerSize = (sideSpace - 8).clamp(100.0, 140.0).toDouble();

              return Stack(
                children: [
                  Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints:
                      const BoxConstraints(maxWidth: _contentMaxWidth),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                        child: Column(
                          children: [
                            // Pantalla estrecha: la mascota ocupa su fila.
                            if (showMascot && !roomy) ...[
                              const Align(
                                alignment: Alignment.centerRight,
                                child: Mascot(size: 72),
                              ),
                              const SizedBox(height: 4),
                            ],
                            if (_tutorView) ...[
                              _buildTutorModeSwitch(),
                              const SizedBox(height: 12),
                            ],
                            _buildHeader(
                              showText: showText,
                              showPictos: showPictos,
                            ),
                            const SizedBox(height: 8),
                            _buildArrow(
                              up: true,
                              enabled: _firstSlot > 0,
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: _buildGrid(
                                showText: showText,
                                showPictos: showPictos,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _buildArrow(
                              up: false,
                              enabled: _firstSlot + _visible < _slotsPerDay,
                            ),
                            if (buttons.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              ...buttons,
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Mascota en la esquina superior derecha de la ventana.
                  if (roomy)
                    Positioned(
                      top: 8,
                      right: 16,
                      child: Mascot(size: cornerSize),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTutorModeSwitch() {
    return SegmentedButton<bool>(
      segments: const [
        ButtonSegment<bool>(
          value: false,
          icon: Icon(Icons.today),
          label: Text('Hoy'),
        ),
        ButtonSegment<bool>(
          value: true,
          icon: Icon(Icons.calendar_view_week),
          label: Text('Semana'),
        ),
      ],
      selected: {_week},
      onSelectionChanged: (selection) => _setTutorWeek(selection.first),
    );
  }

  Widget _buildHeader({
    required bool showText,
    required bool showPictos,
  }) {
    final text = Theme.of(context).textTheme;
    const weekdays = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];

    final headerPicto = _week
        ? const TaskPicto('Semana', search: 'calendario')
        : const TaskPicto('Hoy', search: 'hoy');

    if (!_week) {
      return Semantics(
        header: true,
        child: Column(
          children: [
            if (_tutorView && showText)
              Text(
                'Agenda de ${widget.studentName ?? 'este alumno'}',
                style: text.titleMedium,
                textAlign: TextAlign.center,
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (showPictos) TaskPictoImage(headerPicto, size: 44),
                if (showPictos && (showText || !showPictos))
                  const SizedBox(width: 10),
                if (showText || !showPictos)
                  Text(
                    'HOY',
                    style: text.headlineLarge,
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
            if (showText)
              Text(
                ApiClient.formatDate(_today),
                style: text.titleMedium,
                textAlign: TextAlign.center,
              ),
          ],
        ),
      );
    }

    final monday =
    DateTime(_day.year, _day.month, _day.day - (_day.weekday - 1));
    final sunday = DateTime(monday.year, monday.month, monday.day + 6);

    return Row(
      children: [
        IconButton.filledTonal(
          tooltip: 'Día anterior',
          iconSize: 36,
          constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
          onPressed: () => _moveDay(-1),
          icon: const Icon(Icons.arrow_back),
        ),
        Expanded(
          child: Semantics(
            header: true,
            liveRegion: true,
            child: Column(
              children: [
                if (_tutorView && showText)
                  Text(
                    'Agenda de ${widget.studentName ?? 'este alumno'}',
                    style: text.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (showPictos) TaskPictoImage(headerPicto, size: 44),
                    if (showPictos && (showText || !showPictos))
                      const SizedBox(width: 10),
                    if (showText || !showPictos)
                      Text(
                        weekdays[_day.weekday - 1],
                        style: text.headlineLarge,
                        textAlign: TextAlign.center,
                      ),
                  ],
                ),
                if (showText) ...[
                  Text(
                    ApiClient.formatDate(_day),
                    style: text.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    'Semana del ${ApiClient.formatDate(monday)} '
                        'al ${ApiClient.formatDate(sunday)}',
                    style: text.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Día siguiente',
          iconSize: 36,
          constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
          onPressed: () => _moveDay(1),
          icon: const Icon(Icons.arrow_forward),
        ),
      ],
    );
  }

  Widget _buildArrow({required bool up, required bool enabled}) {
    return Center(
      child: IconButton.filledTonal(
        tooltip: up ? 'Horas anteriores' : 'Horas siguientes',
        iconSize: 36,
        constraints: const BoxConstraints(minWidth: 96, minHeight: 56),
        onPressed: enabled ? () => _page(up ? -1 : 1) : null,
        icon: Icon(up ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
      ),
    );
  }

  String _slotLabel(int slot) {
    final minutes = slot * _slotMinutes;
    final h = (minutes ~/ 60).toString().padLeft(2, '0');
    final m = (minutes % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  Widget _buildGrid({
    required bool showText,
    required bool showPictos,
  }) {
    final theme = Theme.of(context);
    final adding = _adding;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _load, child: const Text('Reintentar')),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final visible = (constraints.maxHeight / _minSlotHeight)
            .floor()
            .clamp(1, 4);
        final slotH = constraints.maxHeight / visible;
        final first = _firstSlot.clamp(0, _slotsPerDay - visible);

        if (visible != _visible || first != _firstSlot) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            setState(() {
              _visible = visible;
              _firstSlot = first;
            });
          });
        }

        const labelWidth = 76.0;
        const gap = 8.0;
        final pixelsPerMinute = slotH / _slotMinutes;
        final windowStart = first * _slotMinutes;
        final windowEnd = windowStart + visible * _slotMinutes;

        final segments = _segmentsFor(_shownDay);
        final columns = segments.isEmpty
            ? 1
            : segments.map((s) => s.column).reduce(math.max) + 1;
        final columnWidth =
            (constraints.maxWidth - labelWidth - gap) / columns;

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            for (var i = 0; i < visible; i++)
              Positioned(
                top: i * slotH,
                left: 0,
                right: 0,
                height: slotH,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 2,
                      color: theme.colorScheme.outlineVariant,
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: SizedBox(
                        width: labelWidth,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _slotLabel(first + i),
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            if (adding)
              for (var i = 0; i < visible; i++)
                if (!_slotTaken(segments, (first + i) * _slotMinutes))
                  Positioned(
                    left: labelWidth + gap,
                    right: 0,
                    top: i * slotH + 4,
                    height: slotH - 8,
                    child: _AddSlotButton(
                      time: _slotLabel(first + i),
                      showText: showText,
                      showPictos: showPictos,
                      onTap: () => _addAt(first + i),
                    ),
                  ),

            for (final seg in segments)
              if (seg.end > windowStart && seg.start < windowEnd)
                Positioned(
                  left: labelWidth + gap + seg.column * columnWidth,
                  top: (seg.start - windowStart) * pixelsPerMinute,
                  width: columns > 1 ? columnWidth - 6 : columnWidth,
                  height: math.max(
                    (seg.end - seg.start) * pixelsPerMinute,
                    slotH * 0.6,
                  ),
                  child: _ActivityBlock(
                    activity: seg.activity,
                    showText: showText,
                    showPictograms: showPictos,
                    onDone: () => _markDone(seg.activity),
                    onEdit: seg.activity.isClassTask
                        ? null
                        : () => _editActivity(seg.activity),
                    onDiscard: seg.activity.isClassTask
                        ? null
                        : () => _discard(seg.activity),
                  ),
                ),
          ],
        );
      },
    );
  }

  List<Widget> _buildButtons({
    required bool showText,
    required bool showPictos,
  }) {
    if (_tutorView) {
      if (_tutorAdding) {
        return [
          _buildButton(
            label: 'Terminar de añadir',
            onPressed: _exitAdd,
            showText: showText,
            showPictos: showPictos,
          ),
        ];
      }
      return [
        _buildButton(
          label: _week ? 'Añadir actividades' : 'Añadir actividad',
          onPressed: _enterTutorAdd,
          showText: showText,
          showPictos: showPictos,
        ),
      ];
    }

    if (!context.read<Session>().isCapable) return const [];

    if (_adding) {
      return [
        _buildButton(
          label: 'Terminar de añadir',
          onPressed: _exitAdd,
          showText: showText,
          showPictos: showPictos,
        ),
      ];
    }
    return [
      _buildButton(
        label: _week ? 'Añadir actividades' : 'Añadir actividad',
        onPressed: _goAdd,
        showText: showText,
        showPictos: showPictos,
      ),
    ];
  }

  Widget _buildButton({
    required String label,
    required VoidCallback onPressed,
    required bool showText,
    required bool showPictos,
  }) {
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(64),
        textStyle: Theme.of(context).textTheme.titleLarge,
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showPictos)
            const TaskPictoImage(
              TaskPicto('Añadir', search: 'añadir'),
              size: 34,
            ),
          if (showPictos && (showText || !showPictos))
            const SizedBox(width: 10),
          if (showText || !showPictos) Text(label),
        ],
      ),
    );
  }
}

class _AddSlotButton extends StatelessWidget {
  final String time;
  final bool showText;
  final bool showPictos;
  final VoidCallback onTap;

  const _AddSlotButton({
    required this.time,
    required this.showText,
    required this.showPictos,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: 'Añadir actividad a las $time',
      excludeSemantics: true,
      child: Material(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.hardEdge,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showPictos)
                  const TaskPictoImage(
                    TaskPicto('Añadir', search: 'añadir'),
                    size: 32,
                  ),
                if (showPictos && (showText || !showPictos))
                  const SizedBox(width: 8),
                if (showText || !showPictos)
                  Flexible(
                    child: Text(
                      'Añadir actividad',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActivityBlock extends StatelessWidget {
  final Activity activity;
  final bool showText;
  final bool showPictograms;
  final VoidCallback onDone;
  final VoidCallback? onEdit;
  final VoidCallback? onDiscard;

  const _ActivityBlock({
    required this.activity,
    required this.showText,
    required this.showPictograms,
    required this.onDone,
    this.onEdit,
    this.onDiscard,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final hasText = showText && activity.title.isNotEmpty;
    final hasPicto = showPictograms && activity.titlePictos.isNotEmpty;
    final needsDefaultPicto = showPictograms && !hasPicto;
    final needsTextFallback = !hasText && !hasPicto && !needsDefaultPicto;

    final isClassTask = activity.isClassTask;
    final spokenLabel = activity.title.isNotEmpty ? activity.title : 'Actividad';
    final spokenClass = isClassTask ? '. Tarea de clase' : '';

    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Material(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.hardEdge,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final pictoSize = math.min(56.0, constraints.maxHeight);
              final buttonSize = math.min(48.0, constraints.maxHeight);

              return Row(
                children: [
                  if (hasPicto) ...[
                    SizedBox(
                      width: pictoSize,
                      height: pictoSize,
                      child: Image.network(
                        TaskPicto.urlFor(activity.titlePictos.first),
                        width: pictoSize,
                        height: pictoSize,
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ] else if (needsDefaultPicto) ...[
                    TaskPictoImage(
                      const TaskPicto('Actividad', search: 'tarea'),
                      size: pictoSize,
                    ),
                    const SizedBox(width: 8),
                  ],

                  if (hasText || needsTextFallback || isClassTask)
                    Expanded(
                      child: Semantics(
                        label: '${activity.start}. $spokenLabel$spokenClass',
                        excludeSemantics: true,
                        child: Center(
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              if (hasText || needsTextFallback)
                                Text(
                                  hasText ? activity.title : 'Actividad',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: text.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              if (isClassTask)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: completedGreen,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.black,
                                      width: 2,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.groups_rounded,
                                        color: Colors.black,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'Tarea de clase',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: text.titleSmall?.copyWith(
                                            color: Colors.black,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  const SizedBox(width: 8),

                  _ActionButton(
                    tooltip: 'Hecha',
                    icon: Icons.check,
                    picto: showPictograms
                        ? const TaskPicto('Hecha', search: 'hecho')
                        : null,
                    size: buttonSize,
                    background: completedGreen,
                    foreground: Colors.black,
                    onPressed: onDone,
                  ),

                  if (onEdit != null) ...[
                    const SizedBox(width: 6),
                    _ActionButton(
                      tooltip: 'Editar',
                      icon: Icons.edit,
                      picto: showPictograms
                          ? const TaskPicto('Editar', search: 'escribir')
                          : null,
                      size: buttonSize,
                      background: scheme.secondaryContainer,
                      foreground: scheme.onSecondaryContainer,
                      onPressed: onEdit!,
                    ),
                  ],

                  if (onDiscard != null) ...[
                    const SizedBox(width: 6),
                    _ActionButton(
                      tooltip: 'Descartar',
                      icon: Icons.close,
                      picto: showPictograms
                          ? const TaskPicto('Descartar', search: 'cerrar')
                          : null,
                      size: buttonSize,
                      background: scheme.secondaryContainer,
                      foreground: scheme.onSecondaryContainer,
                      onPressed: onDiscard!,
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final TaskPicto? picto;
  final double size;
  final Color background;
  final Color foreground;
  final VoidCallback onPressed;

  const _ActionButton({
    required this.tooltip,
    required this.icon,
    this.picto,
    required this.size,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final child = picto != null
        ? TaskPictoImage(picto!, size: size * 0.65)
        : Icon(icon);

    return IconButton.filled(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: size * 0.6,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        fixedSize: Size(size, size),
        minimumSize: Size(size, size),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: child,
    );
  }
}