import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/activity.dart';
import '../state/session.dart';

// region Datos de entrada

// Lo que se le pasa al formulario por la ruta (`extra`).
class ActivityFormArgs {
  // Alumno al que pertenece la actividad.
  final String studentId;

  // Actividad que se edita. Si es null, el formulario es de alta.
  final Activity? activity;

  const ActivityFormArgs({required this.studentId, this.activity});
}

// endregion

// Formulario para crear (HU-31 y HU-25) o editar una actividad.
// Al guardar con éxito vuelve atrás con `true`, para que la lista se recargue.
class ActivityFormScreen extends StatefulWidget {
  final String studentId;
  final Activity? activity;

  const ActivityFormScreen({super.key, required this.studentId, this.activity});

  @override
  State<ActivityFormScreen> createState() => _ActivityFormScreenState();
}

class _ActivityFormScreenState extends State<ActivityFormScreen> {
  // region Estado

  // Descripción (opcional). Es el texto principal de la tarjeta.
  final _description = TextEditingController();

  // Día y horas elegidos (null = todavía sin elegir).
  DateTime? _date;
  TimeOfDay? _start;
  TimeOfDay? _end;

  // Mientras guarda se bloquean los botones.
  bool _saving = false;

  // Mensaje de error: de validación o de la API (null = sin error).
  String? _error;

  // true si se está editando una actividad que ya existe.
  bool get _editing => widget.activity != null;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    final a = widget.activity;
    if (a != null) {
      // Edición: se rellena con los datos de la actividad.
      _description.text = a.description ?? '';
      _date = a.date;
      _start = _toTimeOfDay(a.start);
      _end = _toTimeOfDay(a.end);
    } else {
      // Alta: el día empieza en hoy y las horas se eligen.
      final now = DateTime.now();
      _date = DateTime(now.year, now.month, now.day);
    }
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  // endregion

  // region Elegir día y horas

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  // Selector de hora en formato de 24 horas, como "08:30" (el de la API).
  Future<TimeOfDay?> _pickTime(TimeOfDay? current) {
    return showTimePicker(
      context: context,
      initialTime: current ?? const TimeOfDay(hour: 8, minute: 0),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
  }

  Future<void> _pickStart() async {
    final picked = await _pickTime(_start);
    if (picked != null) setState(() => _start = picked);
  }

  Future<void> _pickEnd() async {
    final picked = await _pickTime(_end);
    if (picked != null) setState(() => _end = picked);
  }

  // "08:30" (o "08:30:00") -> TimeOfDay.
  static TimeOfDay _toTimeOfDay(String time) {
    final parts = time.split(':');
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 0,
      minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
    );
  }

  // Minutos desde las 00:00, para comparar dos horas.
  int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

  // endregion

  // region Guardar

  // Valida y guarda: crea la actividad o, si se está editando, la modifica.
  Future<void> _save() async {
    final date = _date;
    final start = _start;
    final end = _end;

    // La API pide día y las dos horas; la descripción es opcional.
    if (date == null || start == null || end == null) {
      setState(() => _error = 'Elige el día y las dos horas.');
      return;
    }
    if (_minutes(end) <= _minutes(start)) {
      setState(
            () => _error = 'La hora de fin tiene que ser después de la de inicio.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final api = context.read<Session>().api;
      // Formato de la API (se define en ApiClient.formatDate y formatTime).
      final dateText = ApiClient.formatDate(date);
      final startText = ApiClient.formatTime(start.hour, start.minute);
      final endText = ApiClient.formatTime(end.hour, end.minute);
      final description = _description.text.trim();

      final existing = widget.activity;
      if (existing == null) {
        await api.createActivity(
          widget.studentId,
          date: dateText,
          start: startText,
          end: endText,
          description: description,
        );
      } else {
        await api.updateActivity(
          widget.studentId,
          existing.id,
          date: dateText,
          start: startText,
          end: endText,
          description: description,
        );
      }
      if (!mounted) return;
      // Vuelve a la lista avisando de que hay que recargarla.
      context.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) context.read<Session>().logout();
    } catch (e) {
      // Por ejemplo, una respuesta con un formato inesperado.
      debugPrint('Error al guardar la actividad: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido guardar la actividad.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final isStaff = context.watch<Session>().isStaff;
    final theme = Theme.of(context);
    final text = theme.textTheme;

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Align(
          // Tutores y administración, a la izquierda; alumnos, centrado.
          alignment: isStaff ? Alignment.topLeft : Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(32),
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    _editing ? 'Editar actividad' : 'Nueva actividad',
                    style: text.headlineMedium,
                  ),
                ),
                const SizedBox(height: 32),

                // Descripción (opcional).
                TextField(
                  controller: _description,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Descripción (opcional)',
                  ),
                ),
                const SizedBox(height: 24),

                // Día.
                _PickerButton(
                  icon: Icons.calendar_today,
                  label: 'Día',
                  value: _date == null ? null : ApiClient.formatDate(_date!),
                  onPressed: _pickDate,
                ),
                const SizedBox(height: 16),

                // Hora de inicio y de fin.
                Row(
                  children: [
                    Expanded(
                      child: _PickerButton(
                        icon: Icons.schedule,
                        label: 'Inicio',
                        value: _start == null
                            ? null
                            : ApiClient.formatTime(_start!.hour, _start!.minute),
                        onPressed: _pickStart,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _PickerButton(
                        icon: Icons.schedule,
                        label: 'Fin',
                        value: _end == null
                            ? null
                            : ApiClient.formatTime(_end!.hour, _end!.minute),
                        onPressed: _pickEnd,
                      ),
                    ),
                  ],
                ),

                // Error de validación o de la API.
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

                // Guardar y cancelar.
                Row(
                  children: [
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      )
                          : const Text('Guardar'),
                    ),
                    const SizedBox(width: 12),
                    TextButton(
                      onPressed: _saving ? null : () => context.pop(),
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

// endregion
}

// region Botón de selector

// Botón grande que muestra lo elegido ("Día: 04/11/26") y abre su selector.
// Si no hay nada elegido, pone "Elegir".
class _PickerButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback onPressed;

  const _PickerButton({
    required this.icon,
    required this.label,
    required this.value,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$label: ${value ?? 'sin elegir'}. Pulsa para cambiarlo',
      excludeSemantics: true,
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: onPressed,
          icon: Icon(icon, size: 28),
          label: Text('$label: ${value ?? 'Elegir'}'),
        ),
      ),
    );
  }
}

// endregion