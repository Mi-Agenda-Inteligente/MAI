import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/activity.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import '../widgets/task_pictos.dart';
import 'center_tasks_screen.dart';

/// Pantalla para elegir fecha y hora de una tarea de centro asignada a un alumno.
class AssignCenterTaskScheduleScreen extends StatefulWidget {
  /// Tipo de tarea de centro que se asigna.
  final CenterTaskType task;
  /// Alumno al que se asigna la tarea.
  final AppUser student;

  /// Crea la pantalla de planificación para la tarea y el alumno indicados.
  const AssignCenterTaskScheduleScreen({
    super.key,
    required this.task,
    required this.student,
  });

  @override
  State<AssignCenterTaskScheduleScreen> createState() =>
      _AssignCenterTaskScheduleScreenState();
}

class _AssignCenterTaskScheduleScreenState
    extends State<AssignCenterTaskScheduleScreen> {
  bool _multiDay = false;
  bool _saving = false;

  late DateTime _singleDate;
  late Set<DateTime> _selectedDays;
  late DateTime _displayedMonth;

  late TimeOfDay _start;
  late TimeOfDay _end;

  String? _error;

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = _dayOnly(now);
    _singleDate = today;
    _selectedDays = {today};
    _displayedMonth = DateTime(today.year, today.month, 1);

    final first = DateTime(now.year, now.month, now.day, now.hour + 1);
    final last = first.add(const Duration(hours: 1));
    _start = TimeOfDay(hour: first.hour, minute: 0);
    _end = TimeOfDay(hour: last.hour, minute: 0);
  }

  int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

  void _toggleDay(DateTime day) {
    final normalized = _dayOnly(day);
    setState(() {
      if (_selectedDays.contains(normalized)) {
        if (_selectedDays.length > 1) {
          _selectedDays.remove(normalized);
        }
      } else {
        _selectedDays.add(normalized);
      }
    });
  }

  Future<void> _assign() async {
    final days = _multiDay
        ? (_selectedDays.toList()..sort())
        : <DateTime>[_singleDate];

    if (days.isEmpty) {
      setState(() => _error = 'Selecciona al menos un día en el calendario.');
      return;
    }
    if (_minutes(_end) <= _minutes(_start)) {
      setState(
        () => _error = 'La hora de fin tiene que ser después de la de inicio.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final session = context.read<Session>();
    final api = session.api;

    try {
      final pictoId = await TaskArasaacIds.of(widget.task.pictoKeyword);
      final pictogramas = pictoId != null ? <int>[pictoId] : const <int>[];

      final encodedText = Activity.encodeText(
        widget.task.title,
        widget.task.description,
        isCenterTask: true,
      );

      final taskTipo = switch (widget.task) {
        CenterTaskType.diningRoom => 'comedor',
        CenterTaskType.monthlyMenu => 'menu',
        _ => 'personal',
      };

      for (final day in days) {
        final startText = ApiClient.formatApiDateTime(
          day,
          _start.hour,
          _start.minute,
        );
        final endText = ApiClient.formatApiDateTime(
          day,
          _end.hour,
          _end.minute,
        );

        await api.createActivity(
          widget.student.id,
          pictogramas: pictogramas,
          description: encodedText,
          start: startText,
          end: endText,
          tipo: taskTipo,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: Colors.green.shade700,
            content: Text(
              'Tarea "${widget.task.title}" asignada a ${widget.student.username}.',
            ),
          ),
        );
      // Cierra las dos pantallas del flujo de asignación (horario y selección
      // de alumno) para volver directamente a Tareas del centro.
      var popped = 0;
      Navigator.of(context).popUntil((route) => popped++ >= 2 || route.isFirst);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Error al asignar tarea del centro: $e');
      if (!mounted) return;
      setState(() => _error = 'No se ha podido asignar la tarea.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final sortedDays = _selectedDays.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(
          onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
        ),
        title: Text(widget.task.title),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(32),
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Asignar a ${widget.student.username}',
                    style: text.headlineMedium,
                  ),
                ),
                const SizedBox(height: 24),

                // Selector Un día / Varios días
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment<bool>(
                      value: false,
                      icon: Icon(Icons.today),
                      label: Text('Un día'),
                    ),
                    ButtonSegment<bool>(
                      value: true,
                      icon: Icon(Icons.date_range),
                      label: Text('Varios días'),
                    ),
                  ],
                  selected: {_multiDay},
                  onSelectionChanged: _saving
                      ? null
                      : (selection) {
                          setState(() {
                            _multiDay = selection.first;
                            if (_multiDay &&
                                !_selectedDays.contains(_singleDate)) {
                              _selectedDays = {_singleDate};
                            } else if (!_multiDay && _selectedDays.isNotEmpty) {
                              final sorted = _selectedDays.toList()..sort();
                              _singleDate = sorted.first;
                            }
                          });
                        },
                ),
                const SizedBox(height: 20),

                // Calendario
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer.withAlpha(90),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: _multiDay
                      ? _MultiDayCalendar(
                          month: _displayedMonth,
                          selectedDays: _selectedDays,
                          onMonthChanged: (m) =>
                              setState(() => _displayedMonth = m),
                          onDayToggled: _toggleDay,
                        )
                      : CalendarDatePicker(
                          initialDate: _singleDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                          onDateChanged: (d) =>
                              setState(() => _singleDate = _dayOnly(d)),
                        ),
                ),

                if (_multiDay) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final d in sortedDays)
                        Chip(
                          label: Text(ApiClient.formatDate(d)),
                          onDeleted: sortedDays.length > 1
                              ? () => _toggleDay(d)
                              : null,
                        ),
                    ],
                  ),
                ],

                const SizedBox(height: 28),

                // Selector de hora (idéntico al de activity_form_screen.dart)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _DigitalTimeField(
                        label: 'Inicio',
                        value: _start,
                        onChanged: (t) => setState(() => _start = t),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _DigitalTimeField(
                        label: 'Fin',
                        value: _end,
                        onChanged: (t) => setState(() => _end = t),
                      ),
                    ),
                  ],
                ),

                if (_error != null) ...[
                  const SizedBox(height: 24),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: text.titleMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 32),

                Row(
                  children: [
                    FilledButton(
                      onPressed: _saving ? null : _assign,
                      child: _saving
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 3),
                            )
                          : const Text('Asignar'),
                    ),
                    const SizedBox(width: 12),
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).maybePop(),
                      child: const Text('Cancelar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// region Calendario multiselección

class _MultiDayCalendar extends StatelessWidget {
  final DateTime month;
  final Set<DateTime> selectedDays;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onDayToggled;

  const _MultiDayCalendar({
    required this.month,
    required this.selectedDays,
    required this.onMonthChanged,
    required this.onDayToggled,
  });

  static const _monthNames = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  static const _weekDays = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;

    final firstOfMonth = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingEmpty = firstOfMonth.weekday - 1;
    final totalCells = leadingEmpty + daysInMonth;
    final rows = (totalCells / 7).ceil();

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: 'Mes anterior',
              icon: const Icon(Icons.chevron_left),
              onPressed: () =>
                  onMonthChanged(DateTime(month.year, month.month - 1, 1)),
            ),
            Text(
              '${_monthNames[month.month - 1]} ${month.year}',
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            IconButton(
              tooltip: 'Mes siguiente',
              icon: const Icon(Icons.chevron_right),
              onPressed: () =>
                  onMonthChanged(DateTime(month.year, month.month + 1, 1)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final w in _weekDays)
              Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (var r = 0; r < rows; r++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: _buildCell(
                      context,
                      cellIndex: r * 7 + c,
                      leadingEmpty: leadingEmpty,
                      daysInMonth: daysInMonth,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCell(
    BuildContext context, {
    required int cellIndex,
    required int leadingEmpty,
    required int daysInMonth,
  }) {
    final dayNumber = cellIndex - leadingEmpty + 1;
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox(height: 44);
    }

    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final date = DateTime(month.year, month.month, dayNumber);
    final selected = selectedDays.contains(date);

    return Center(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => onDayToggled(date),
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? scheme.primary : Colors.transparent,
            shape: BoxShape.circle,
          ),
          child: Text(
            '$dayNumber',
            style: text.bodyLarge?.copyWith(
              fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
              color: selected ? scheme.onPrimary : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

// endregion

// region Reloj digital (mismo widget que en activity_form_screen.dart)

class _DigitalTimeField extends StatefulWidget {
  final String label;
  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;

  const _DigitalTimeField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  State<_DigitalTimeField> createState() => _DigitalTimeFieldState();
}

class _DigitalTimeFieldState extends State<_DigitalTimeField> {
  final _hFocus = FocusNode();
  final _mFocus = FocusNode();
  late final _h = TextEditingController(text: _two(widget.value.hour));
  late final _m = TextEditingController(text: _two(widget.value.minute));

  static String _two(int n) => n.toString().padLeft(2, '0');

  @override
  void initState() {
    super.initState();
    _hFocus.addListener(() {
      if (!_hFocus.hasFocus) _h.text = _two(widget.value.hour);
    });
    _mFocus.addListener(() {
      if (!_mFocus.hasFocus) _m.text = _two(widget.value.minute);
    });
  }

  @override
  void didUpdateWidget(_DigitalTimeField old) {
    super.didUpdateWidget(old);
    if (int.tryParse(_h.text) != widget.value.hour) {
      _h.text = _two(widget.value.hour);
    }
    if (int.tryParse(_m.text) != widget.value.minute) {
      _m.text = _two(widget.value.minute);
    }
  }

  @override
  void dispose() {
    _hFocus.dispose();
    _mFocus.dispose();
    _h.dispose();
    _m.dispose();
    super.dispose();
  }

  void _stepHour(int delta) => widget.onChanged(
    TimeOfDay(
      hour: (widget.value.hour + delta + 24) % 24,
      minute: widget.value.minute,
    ),
  );

  void _stepMinute(int delta) => widget.onChanged(
    TimeOfDay(
      hour: widget.value.hour,
      minute: (widget.value.minute + delta + 60) % 60,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      container: true,
      label:
          '${widget.label}: ${_two(widget.value.hour)}:${_two(widget.value.minute)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          // En pantallas estrechas las casillas se encogen para no desbordar.
          LayoutBuilder(
            builder: (context, constraints) {
              final boxWidth = ((constraints.maxWidth - 24) / 2)
                  .clamp(48.0, 80.0)
                  .toDouble();
              // Si aun así no cabe, se reduce entero: nunca desborda.
              return FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _digitColumn(
                      width: boxWidth,
                      controller: _h,
                      focus: _hFocus,
                      max: 23,
                      upTooltip: 'Subir hora',
                      downTooltip: 'Bajar hora',
                      onUp: () => _stepHour(1),
                      onDown: () => _stepHour(-1),
                      onTyped: (v) => widget.onChanged(
                        TimeOfDay(hour: v, minute: widget.value.minute),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(':', style: theme.textTheme.displaySmall),
                    ),
                    _digitColumn(
                      width: boxWidth,
                      controller: _m,
                      focus: _mFocus,
                      max: 59,
                      upTooltip: 'Subir minutos',
                      downTooltip: 'Bajar minutos',
                      onUp: () => _stepMinute(1),
                      onDown: () => _stepMinute(-1),
                      onTyped: (v) => widget.onChanged(
                        TimeOfDay(hour: widget.value.hour, minute: v),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _digitColumn({
    required double width,
    required TextEditingController controller,
    required FocusNode focus,
    required int max,
    required String upTooltip,
    required String downTooltip,
    required VoidCallback onUp,
    required VoidCallback onDown,
    required ValueChanged<int> onTyped,
  }) {
    final style = Theme.of(context).textTheme.displaySmall;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: upTooltip,
          iconSize: 36,
          icon: const Icon(Icons.keyboard_arrow_up),
          onPressed: onUp,
        ),
        SizedBox(
          width: width,
          child: TextField(
            controller: controller,
            focusNode: focus,
            textAlign: TextAlign.center,
            style: style,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
              _MaxValueFormatter(max),
            ],
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 8),
            ),
            onTap: () => controller.selection = TextSelection(
              baseOffset: 0,
              extentOffset: controller.text.length,
            ),
            onChanged: (t) {
              final v = int.tryParse(t);
              if (v != null) onTyped(v);
            },
          ),
        ),
        IconButton(
          tooltip: downTooltip,
          iconSize: 36,
          icon: const Icon(Icons.keyboard_arrow_down),
          onPressed: onDown,
        ),
      ],
    );
  }
}

class _MaxValueFormatter extends TextInputFormatter {
  final int max;

  const _MaxValueFormatter(this.max);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) return newValue;
    final v = int.tryParse(newValue.text);
    return (v != null && v <= max) ? newValue : oldValue;
  }
}

// endregion