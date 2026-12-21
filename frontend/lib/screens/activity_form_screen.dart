import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/activity.dart';
import '../models/plan_b.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import '../widgets/task_pictos.dart';
import '../widgets/ui_pictos.dart';
import 'plan_b_form_screen.dart' show PlanBFormArgs;

// region Datos de entrada

/// Datos de entrada del formulario de actividad (llegan por la ruta).
class ActivityFormArgs {
  /// Alumno al que pertenece la actividad (null si es de una clase).
  final String? studentId;

  /// Clase a la que pertenece la actividad (null si es de un alumno).
  final int? classId;

  /// Actividad que se edita. Si es null, el formulario es de alta.
  final Activity? activity;

  /// Hueco de la agenda en el que se crea la actividad (inicio y fin). Si es
  /// null, el alta empieza en la próxima hora en punto.
  final DateTimeRange? slot;

  /// true = formulario sencillo de la agenda del alumno: solo título y UN
  /// pictograma. No se puede cambiar el día ni la hora: los pone el hueco (o
  /// los que ya tenía la actividad). La descripción, si la tenía, se conserva.
  final bool simple;

  /// true = formulario del tutor desde la agenda: título y descripción (con
  /// texto y pictogramas), tomando día y hora del hueco o de la actividad
  /// sin selectores manuales de fecha/hora.
  final bool tutor;

  /// Crea los argumentos del formulario de actividad.
  const ActivityFormArgs({
    this.studentId,
    this.classId,
    this.activity,
    this.slot,
    this.simple = false,
    this.tutor = false,
  }) : assert(studentId != null || classId != null);
}

/// Formulario para crear o editar una actividad de un alumno o de una clase.
class ActivityFormScreen extends StatefulWidget {
  /// Alumno al que pertenece la actividad, si es personal.
  final String? studentId;
  /// Clase a la que pertenece la actividad, si es de clase.
  final int? classId;
  /// Actividad que se edita, o null para crear una nueva.
  final Activity? activity;
  /// Hueco de la agenda usado como inicio y fin propuestos.
  final DateTimeRange? slot;
  /// Activa el formulario sencillo de la agenda del alumno.
  final bool simple;
  /// Activa el formulario reducido para tutores.
  final bool tutor;

  /// Crea el formulario con los datos de la actividad y el modo de edición.
  const ActivityFormScreen({
    super.key,
    this.studentId,
    this.classId,
    this.activity,
    this.slot,
    this.simple = false,
    this.tutor = false,
  }) : assert(studentId != null || classId != null);

  @override
  State<ActivityFormScreen> createState() => _ActivityFormScreenState();
}

class _ActivityFormScreenState extends State<ActivityFormScreen> {
  // region Estado

  // Título (obligatorio: texto, pictogramas o ambos) y descripción (opcional).
  // El texto y los pictogramas son campos separados. La API guarda una sola
  // descripción y una sola lista de pictogramas, así que al guardar se juntan
  // con Activity.encodeText y Activity.encodePictos.
  final _title = TextEditingController();
  List<Picto> _titlePictos = [];
  final _description = TextEditingController();
  List<Picto> _descriptionPictos = [];

  // Día de inicio, día de fin y horas. En el alta se rellenan con el hueco
  // de la agenda o, si no hay, con la próxima hora en punto y una hora de
  // duración (ver initState).
  late DateTime _startDate;
  late DateTime _endDate;
  late TimeOfDay _start;
  late TimeOfDay _end;

  // Mientras guarda se bloquean los botones.
  bool _saving = false;

  // Mensaje de error: de validación o de la API (null = sin error).
  String? _error;

  // Plan B de la actividad (null = sin plan B). Solo lo eligen los tutores.
  int? _planId;
  List<PlanB> _plans = [];
  bool _plansLoading = false;
  String? _plansError;

  // La sección de plan B solo existe para tutores y solo en actividades de
  // un alumno. Los alumnos, aunque creen sus propias actividades, no la ven.
  bool get _showPlanB =>
      context.read<Session>().isTutor && widget.studentId != null && !_simple;

  // true si se está editando una actividad que ya existe.
  bool get _editing => widget.activity != null;

  // true = formulario sencillo (el de la agenda del alumno).
  bool get _simple => widget.simple;

  // true = formulario de tutor sobre una franja (título + descripción, sin
  // selectores manuales de fecha y hora).
  bool get _tutor => widget.tutor;

  // En _simple y en _tutor el día y la hora vienen dados por el hueco o la
  // actividad y no se eligen con selectores manuales.
  bool get _fixedSchedule => _simple || _tutor;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    final a = widget.activity;
    _planId = a?.planId;
    if (_showPlanB) {
      _plansLoading = true;
      _loadPlans();
    }
    final slot = widget.slot;
    if (a != null) {
      // Edición: se rellena con los datos de la actividad. El modelo ya
      // separó título y descripción al leer de la API.
      _title.text = a.title;
      _titlePictos = a.titlePictos.map(Picto.fromId).toList();
      _description.text = a.description;
      _descriptionPictos = a.descriptionPictos.map(Picto.fromId).toList();
      _startDate = a.startDate;
      _endDate = a.endDate;
      _start = _toTimeOfDay(a.start);
      _end = _toTimeOfDay(a.end);
    } else if (slot != null) {
      // Alta desde un hueco de la agenda: el día y la hora salen del hueco.
      _startDate = DateTime(slot.start.year, slot.start.month, slot.start.day);
      _endDate = DateTime(slot.end.year, slot.end.month, slot.end.day);
      _start = TimeOfDay.fromDateTime(slot.start);
      _end = TimeOfDay.fromDateTime(slot.end);
    } else {
      // Alta: empieza en la próxima hora en punto y dura una hora, para que
      // una tarea creada sin tocar las horas siempre quede en el futuro y
      // salga en "próximas actividades". DateTime se encarga de pasar al día
      // siguiente si la hora siguiente es la 00:00.
      final now = DateTime.now();
      final first = DateTime(now.year, now.month, now.day, now.hour + 1);
      final last = first.add(const Duration(hours: 1));
      _startDate = DateTime(first.year, first.month, first.day);
      _endDate = DateTime(last.year, last.month, last.day);
      _start = TimeOfDay(hour: first.hour, minute: 0);
      _end = TimeOfDay(hour: last.hour, minute: 0);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  // endregion

  // region Plan B

  Future<void> _loadPlans() async {
    final session = context.read<Session>();
    try {
      final data = await session.api.getPlansB();
      final plans = data.map(PlanB.fromJson).toList()
        ..sort(
          (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
        );
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _plansError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _plansError = e.message);
    } catch (e) {
      debugPrint('Error al cargar los planes B: $e');
      if (!mounted) return;
      setState(() => _plansError = 'No he podido cargar tus planes B.');
    } finally {
      if (mounted) setState(() => _plansLoading = false);
    }
  }

  Future<void> _reloadPlans() {
    setState(() {
      _plansLoading = true;
      _plansError = null;
    });
    return _loadPlans();
  }

  // Abre el formulario de planes B para crear uno sin salir de la actividad.
  Future<void> _createPlanB() async {
    final created = await context.push<bool>(
      '/tutor/planb/form',
      extra: const PlanBFormArgs(),
    );
    if (created == true && mounted) _reloadPlans();
  }

  // endregion

  // region Días y horas

  // Selector de día: calendario en español, sin el modo de escribir la fecha
  // a mano (más simple y con menos errores) y con textos claros.
  Future<DateTime?> _pickDate({
    required DateTime initial,
    required DateTime first,
    required String help,
  }) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: DateTime(2100),
      locale: const Locale('es', 'ES'),
      helpText: help,
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
  }

  Future<void> _pickStartDate() async {
    final picked = await _pickDate(
      initial: _startDate,
      first: DateTime(2000),
      help: 'Elige el día de inicio',
    );
    if (picked == null) return;
    setState(() {
      _startDate = picked;
      // Si el inicio pasa del fin, el fin se mueve con él.
      if (_endDate.isBefore(_startDate)) _endDate = _startDate;
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await _pickDate(
      initial: _endDate,
      // El fin no puede ser antes del inicio.
      first: _startDate,
      help: 'Elige el día de fin',
    );
    if (picked != null) setState(() => _endDate = picked);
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

  // Cuándo es la actividad, en texto (cuando el horario viene fijado por la
  // franja o por la actividad): "07/12/26, 10:30 - 11:00".
  String get _whenSummary {
    String hhmm(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';
    final day = ApiClient.formatDate(_startDate);
    if (_endDate == _startDate) return '$day, ${hhmm(_start)} - ${hhmm(_end)}';
    return '$day ${hhmm(_start)} - '
        '${ApiClient.formatDate(_endDate)} ${hhmm(_end)}';
  }

  // endregion

  // region Guardar

  // Valida y guarda: crea la actividad o, si se está editando, la modifica.
  Future<void> _save() async {
    final title = _title.text.trim();
    final description = _description.text.trim();

    // El título es obligatorio: hace falta texto, pictogramas o ambos. Si el
    // alumno no tiene activados los pictogramas (formulario sencillo), el
    // mensaje solo habla de escribir.
    if (title.isEmpty && _titlePictos.isEmpty) {
      final canPickPictos = !_simple || context.read<Session>().showPictograms;
      setState(
        () => _error = canPickPictos
            ? 'Pon un título: escribe algo o elige un pictograma.'
            : 'Pon un título: escribe algo.',
      );
      return;
    }
    // Si el horario no viene fijado por la franja, se validan días y horas.
    if (!_fixedSchedule) {
      if (_endDate.isBefore(_startDate)) {
        setState(
          () => _error = 'El día de fin no puede ser antes del de inicio.',
        );
        return;
      }
      // La hora de fin solo se compara con la de inicio si es el mismo día.
      if (_endDate == _startDate && _minutes(_end) <= _minutes(_start)) {
        setState(
          () =>
              _error = 'La hora de fin tiene que ser después de la de inicio.',
        );
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final api = context.read<Session>().api;
      // La API recibe fecha y hora juntas: "2026-11-03T10:00:00".
      final startText = ApiClient.formatApiDateTime(
        _startDate,
        _start.hour,
        _start.minute,
      );
      final endText = ApiClient.formatApiDateTime(
        _endDate,
        _end.hour,
        _end.minute,
      );

      // La API solo tiene un texto y una lista de ids, así que se juntan
      // título y descripción (ver Activity.encodeText y Activity.encodePictos).
      final text = Activity.encodeText(title, description);
      final pictogramas = Activity.encodePictos(
        _titlePictos.map((p) => p.id).toList(),
        _descriptionPictos.map((p) => p.id).toList(),
      );

      final existing = widget.activity;
      final classId = widget.classId;
      if (classId != null) {
        if (existing == null) {
          await api.createClassActivity(
            classId,
            pictogramas: pictogramas,
            description: text,
            start: startText,
            end: endText,
          );
        } else {
          await api.updateClassActivity(
            classId,
            existing.id,
            pictogramas: pictogramas,
            description: text,
            start: startText,
            end: endText,
          );
        }
      } else {
        final studentId = widget.studentId!;
        if (existing == null) {
          await api.createActivity(
            studentId,
            pictogramas: pictogramas,
            description: text,
            start: startText,
            end: endText,
            planId: _planId,
            // Quien no es tutor reenvía el plan B que ya tenía la actividad
            // (sin poder cambiarlo) para que no se pierda al editar.
            includePlanB: _showPlanB || _planId != null,
          );
        } else {
          await api.updateActivity(
            studentId,
            existing.id,
            pictogramas: pictogramas,
            description: text,
            start: startText,
            end: endText,
            planId: _planId,
            // Quien no es tutor reenvía el plan B que ya tenía la actividad
            // (sin poder cambiarlo) para que no se pierda al editar.
            includePlanB: _showPlanB || _planId != null,
          );
        }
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
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final showDescription = !_simple;
    final showDateTimePickers = !_fixedSchedule;

    // En el formulario sencillo del alumno, el campo de pictogramas del título
    // solo se ofrece si tiene activada la opción "Alumno con pictogramas".
    // Los formularios del tutor y el completo lo muestran siempre.
    final showTitlePictos = !_simple || context.watch<Session>().showPictograms;

    // Título de la pantalla. En el formulario sencillo lleva pictograma
    // (el de actividad para crear, el lápiz para editar); en los demás, solo texto.
    final screenTitle = _editing ? 'Editar actividad' : 'Nueva actividad';

    // Campo del título (texto) y campo de pictogramas. En el formulario
    // sencillo el pictograma va primero y grande: es lo principal.
    final titleField = TextField(
      controller: _title,
      maxLines: 1,
      textCapitalization: TextCapitalization.sentences,
      style: text.bodyLarge,
      decoration: const InputDecoration(labelText: 'Título'),
    );
    final pictoField = _PictoField(
      label: _simple ? 'Pictograma' : 'Pictogramas del título',
      maxPictos: _simple ? 1 : null,
      simple: _simple,
      pictos: _titlePictos,
      onPictosChanged: (list) => setState(() => _titlePictos = list),
    );

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: _saving ? null : () => context.pop()),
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
                  child: _simple
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: PictoLabel(
                            picto: _editing ? UiPictos.edit : UiPictos.activity,
                            text: screenTitle,
                            pictoSize: 56,
                            style: text.headlineMedium,
                          ),
                        )
                      : Text(screenTitle, style: text.headlineMedium),
                ),
                const SizedBox(height: 32),

                // Horario fijado por la franja o actividad (sin selectores
                // manuales de fecha ni hora). En el formulario sencillo lleva
                // el pictograma del reloj.
                if (_fixedSchedule) ...[
                  Semantics(
                    label: 'Cuándo: $_whenSummary',
                    excludeSemantics: true,
                    child: _simple
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: PictoLabel(
                              picto: UiPictos.clock,
                              text: _whenSummary,
                              pictoSize: 44,
                              style: text.titleLarge,
                            ),
                          )
                        : Text(_whenSummary, style: text.titleLarge),
                  ),
                  const SizedBox(height: 24),
                ],

                // Título (obligatorio): texto, pictogramas o ambos, en dos
                // campos separados. En el formulario sencillo del alumno, un
                // solo pictograma (arriba y grande) y después el texto.
                if (_simple) ...[
                  if (showTitlePictos) ...[
                    pictoField,
                    const SizedBox(height: 16),
                  ],
                  titleField,
                ] else ...[
                  titleField,
                  const SizedBox(height: 16),
                  pictoField,
                ],
                const SizedBox(height: 24),

                // Descripción (opcional): texto y pictogramas en el formulario
                // del tutor y en el completo.
                if (showDescription) ...[
                  TextField(
                    controller: _description,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    style: text.bodyLarge,
                    decoration: const InputDecoration(
                      labelText: 'Descripción (opcional)',
                    ),
                  ),
                  const SizedBox(height: 16),
                  _PictoField(
                    label: 'Pictogramas de la descripción (opcional)',
                    pictos: _descriptionPictos,
                    onPictosChanged: (list) =>
                        setState(() => _descriptionPictos = list),
                  ),
                  if (showDateTimePickers) const SizedBox(height: 24),
                ],

                // Plan B (opcional): solo lo eligen los tutores.
                if (_showPlanB) ...[
                  if (!showDateTimePickers) const SizedBox(height: 24),
                  _PlanBPicker(
                    plans: _plans,
                    selectedId: _planId,
                    loading: _plansLoading,
                    error: _plansError,
                    enabled: !_saving,
                    onChanged: (id) => setState(() => _planId = id),
                    onCreate: _createPlanB,
                    onRetry: _reloadPlans,
                  ),
                  const SizedBox(height: 24),
                ],

                // Selectores manuales de días y horas (solo fuera de _simple y
                // _tutor).
                if (showDateTimePickers) ...[
                  Row(
                    children: [
                      Expanded(
                        child: _PickerButton(
                          icon: Icons.calendar_today,
                          label: 'Desde',
                          value: ApiClient.formatDate(_startDate),
                          onPressed: _pickStartDate,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _PickerButton(
                          icon: Icons.event,
                          label: 'Hasta',
                          value: ApiClient.formatDate(_endDate),
                          onPressed: _pickEndDate,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Hora de inicio y de fin (reloj digital).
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
                ],

                // Error de validación o de la API. En el formulario sencillo
                // lleva el pictograma de "Problema".
                if (_error != null) ...[
                  const SizedBox(height: 24),
                  Semantics(
                    liveRegion: true,
                    child: _simple
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: PictoLabel(
                              picto: UiPictos.problem,
                              text: _error!,
                              pictoSize: 44,
                              style: text.titleMedium?.copyWith(
                                color: theme.colorScheme.error,
                              ),
                            ),
                          )
                        : Text(
                            _error!,
                            style: text.titleMedium?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                  ),
                ],
                const SizedBox(height: 32),

                // Guardar y cancelar. En el formulario sencillo son dos
                // botones grandes, con pictograma, que se adaptan al ancho:
                // uno al lado del otro y, en un móvil estrecho, apilados.
                if (_simple)
                  _SaveCancelButtons(
                    saving: _saving,
                    onSave: _saving ? null : _save,
                    onCancel: _saving ? null : () => context.pop(),
                  )
                else
                  Row(
                    children: [
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                ),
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

// region Botón grande

// Tamaños de los botones grandes (Guardar y Cancelar del formulario sencillo).
// Se elige uno según el ancho que hay disponible, para que en un móvil no
// ocupen demasiado. Para ajustarlos basta con cambiar los números de aquí.
class _BigButtonSize {
  // Alto mínimo del botón.
  final double height;

  // Lado del pictograma.
  final double picto;

  // Tamaño de la letra.
  final double font;

  // Relleno a los lados del botón.
  final double padding;

  const _BigButtonSize(this.height, this.picto, this.font, this.padding);

  // Pantallas anchas (tablet, ordenador).
  static const large = _BigButtonSize(104, 56, 26, 24);

  // Ventana o móvil en horizontal: uno al lado del otro, algo más pequeños.
  static const medium = _BigButtonSize(80, 44, 22, 12);

  // Móvil en vertical: uno encima del otro, a todo lo ancho.
  static const small = _BigButtonSize(68, 40, 20, 12);
}

// Los botones Guardar y Cancelar del formulario sencillo. Se colocan según el
// ancho disponible:
//  - ancho (560 px o más): uno al lado del otro, tamaño grande;
//  - medio (de 400 a 560 px): uno al lado del otro, tamaño medio;
//  - estrecho (menos de 400 px, un móvil en vertical): uno encima del otro,
//    a todo lo ancho, tamaño pequeño.
class _SaveCancelButtons extends StatelessWidget {
  final bool saving;
  final VoidCallback? onSave;
  final VoidCallback? onCancel;

  const _SaveCancelButtons({
    required this.saving,
    required this.onSave,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final stacked = width < 400;
        final size = width >= 560
            ? _BigButtonSize.large
            : (stacked ? _BigButtonSize.small : _BigButtonSize.medium);

        final save = _BigButton(
          picto: UiPictos.save,
          text: 'Guardar',
          primary: true,
          loading: saving,
          size: size,
          onPressed: onSave,
        );
        final cancel = _BigButton(
          picto: UiPictos.cancel,
          text: 'Cancelar',
          primary: false,
          size: size,
          onPressed: onCancel,
        );

        // Móvil estrecho: uno encima del otro.
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [save, const SizedBox(height: 12), cancel],
          );
        }

        // Resto: uno al lado del otro, del mismo tamaño.
        return Row(
          children: [
            Expanded(child: save),
            const SizedBox(width: 16),
            Expanded(child: cancel),
          ],
        );
      },
    );
  }
}

// Botón grande con pictograma y texto (según las opciones del alumno), para
// Guardar y Cancelar en el formulario sencillo. `primary` = botón principal
// (relleno); si no, relleno suave. Con `loading` enseña un indicador de carga.
// `size` decide su tamaño (ver _BigButtonSize).
class _BigButton extends StatelessWidget {
  final TaskPicto picto;
  final String text;
  final bool primary;
  final bool loading;
  final _BigButtonSize size;
  final VoidCallback? onPressed;

  const _BigButton({
    required this.picto,
    required this.text,
    required this.primary,
    required this.size,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    // El estilo del texto sale del propio botón (así conserva su color) y
    // solo se agranda.
    final Widget label = loading
        ? SizedBox(
      width: size.picto * 0.6,
      height: size.picto * 0.6,
      child: const CircularProgressIndicator(strokeWidth: 4),
    )
        : Builder(
      builder: (inner) => PictoLabel(
        picto: picto,
        text: text,
        pictoSize: size.picto,
        style: DefaultTextStyle.of(inner).style.copyWith(
          fontSize: size.font,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    final style = FilledButton.styleFrom(
      minimumSize: Size(0, size.height),
      padding: EdgeInsets.symmetric(horizontal: size.padding),
    );

    return primary
        ? FilledButton(onPressed: onPressed, style: style, child: label)
        : FilledButton.tonal(onPressed: onPressed, style: style, child: label);
  }
}

// endregion

// region Botón de selector

// Botón grande que muestra lo elegido ("Desde: 04/11/26") y abre su selector.
class _PickerButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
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
      label: '$label: $value. Pulsa para cambiarlo',
      excludeSemantics: true,
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          icon: Icon(icon, size: 28),
          // La fecha va en su propia línea y nunca se parte.
          label: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$label:'),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value, maxLines: 1, softWrap: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// endregion

// region Reloj digital

// Hora en formato digital "08:30". Se cambia escribiendo las cifras o con las
// flechas de arriba y abajo de las horas y de los minutos.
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
    // Al salir de una casilla se deja con dos cifras ("5" -> "05").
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
    // Cambio desde fuera o con las flechas: se refleja en las casillas.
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

  // Una casilla (horas o minutos) con su flecha arriba y abajo.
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
            // Al pulsar se selecciona todo, para escribir encima directamente.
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

// No deja escribir un número mayor que [max] (23 para horas, 59 para minutos).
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

// region Pictograma

/// Un pictograma de ARASAAC ya elegido: su id (lo que se guarda en la API) y
/// su nombre (para los lectores de pantalla).
class Picto {
  /// Identificador del pictograma en ARASAAC.
  final int id;

  /// Palabra que lo describe (vacía si solo se conoce el id).
  final String label;

  /// Crea un pictograma con su id y etiqueta.
  const Picto(this.id, this.label);

  /// Para pictogramas que vienen de la API propia, donde solo se guarda el id.
  factory Picto.fromId(int id) => Picto(id, '');

  /// URL de la imagen del pictograma en ARASAAC.
  String get url => 'https://static.arasaac.org/pictograms/$id/${id}_300.png';
}

// endregion

// region Campo de pictogramas

// Campo solo de pictogramas (el texto es un campo aparte). Al pulsarlo abre el
// teclado de pictogramas (task_pictos.dart) y enseña dentro del marco los que
// ya están elegidos, cada uno con su "x" para quitarlo.
// - `maxPictos`: máximo de pictogramas al añadir (null = sin límite). Con 1,
//   elegir otro sustituye al anterior.
// - `simple`: versión del formulario sencillo del alumno. El pictograma se ve
//   grande y, si no hay ninguno, el campo enseña "Elegir pictograma" con su
//   dibujo (según las opciones del alumno).

///cosa claude
/// Alias público para reutilizar el campo en el formulario de planes B.
typedef PictoField = _PictoField;

//
class _PictoField extends StatelessWidget {
  final String label;
  final List<Picto> pictos;
  final ValueChanged<List<Picto>> onPictosChanged;
  final int? maxPictos;
  final bool simple;

  const _PictoField({
    required this.label,
    required this.pictos,
    required this.onPictosChanged,
    this.maxPictos,
    this.simple = false,
  });

  Future<void> _openPictos(BuildContext context) async {
    // Si el teclado normal estaba abierto (campo de texto), se cierra.
    FocusScope.of(context).unfocus();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PictoKeyboard(
        initial: pictos,
        maxPictos: maxPictos,
        simple: simple,
        onChanged: onPictosChanged,
      ),
    );
  }

  void _removeAt(int index) {
    final list = List<Picto>.of(pictos)..removeAt(index);
    onPictosChanged(list);
  }

  @override
  Widget build(BuildContext context) {
    // Tamaño de cada pictograma elegido y alto mínimo del campo.
    final size = simple ? 120.0 : 48.0;
    final showHint = simple && pictos.isEmpty;

    return Semantics(
      button: true,
      label: '$label. Pulsa para elegir pictogramas',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openPictos(context),
        child: InputDecorator(
          // En el formulario sencillo el campo vacío no está "vacío": tiene
          // su invitación a elegir, así que la etiqueta se queda arriba.
          isEmpty: pictos.isEmpty && !simple,
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: IconButton(
              tooltip: 'Abrir pictogramas',
              icon: const Icon(Icons.image_search),
              onPressed: () => _openPictos(context),
            ),
          ),
          // Alto mínimo para que el campo vacío sea fácil de pulsar.
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: size),
            child: showHint
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: PictoLabel(
                      picto: UiPictos.add,
                      text: 'Elegir pictograma',
                      pictoSize: 56,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (var i = 0; i < pictos.length; i++)
                        _SelectedPicto(
                          picto: pictos[i],
                          size: size,
                          onRemove: () => _removeAt(i),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

// Pictograma ya elegido, con una "x" para quitarlo.
class _SelectedPicto extends StatelessWidget {
  final Picto picto;
  final VoidCallback onRemove;
  final double size;

  const _SelectedPicto({
    required this.picto,
    required this.onRemove,
    this.size = 72,
  });

  @override
  Widget build(BuildContext context) {
    final name = picto.label.isEmpty ? 'pictograma' : picto.label;
    return Semantics(
      button: true,
      label: 'Quitar $name',
      excludeSemantics: true,
      child: InkWell(
        onTap: onRemove,
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            PictoImage(picto: picto, size: size),
            Positioned(
              top: -6,
              right: -6,
              child: CircleAvatar(
                radius: 11,
                backgroundColor: Theme.of(context).colorScheme.errorContainer,
                child: Icon(
                  Icons.close,
                  size: 14,
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// endregion

// region Hoja de pictogramas

// Hoja inferior con el teclado de task_pictos.dart. Cada pictograma que se
// pulsa se añade al momento al campo (no hay que esperar a "Listo"), así
// que no se pierde nada si se cierra arrastrando o tocando fuera.
class _PictoKeyboard extends StatefulWidget {
  final List<Picto> initial;
  final ValueChanged<List<Picto>> onChanged;

  // Máximo de pictogramas (null = sin límite). Con 1, el nuevo sustituye al
  // anterior.
  final int? maxPictos;

  // true = viene del formulario sencillo del alumno: "Listo" y el texto de
  // ayuda llevan pictograma (según las opciones del alumno).
  final bool simple;

  const _PictoKeyboard({
    required this.initial,
    required this.onChanged,
    this.maxPictos,
    this.simple = false,
  });

  @override
  State<_PictoKeyboard> createState() => _PictoKeyboardState();
}

class _PictoKeyboardState extends State<_PictoKeyboard> {
  late List<Picto> _selected = List.of(widget.initial);

  // Añade el pictograma en cuanto se sabe su id (normalmente ya está en
  // caché, porque su imagen se está viendo en el teclado). Si hay límite, se
  // quedan solo los últimos elegidos.
  Future<void> _add(TaskPicto p) async {
    final id = await p.resolveId();
    if (id == null || !mounted) return;
    var list = [..._selected, Picto(id, p.label)];
    final max = widget.maxPictos;
    if (max != null && list.length > max) {
      list = list.sublist(list.length - max);
    }
    setState(() => _selected = list);
    widget.onChanged(List.of(_selected));
  }

  void _removeAt(int index) {
    setState(() => _selected = List.of(_selected)..removeAt(index));
    widget.onChanged(List.of(_selected));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = MediaQuery.of(context).size.height * 0.9;

    // Texto de ayuda cuando todavía no hay nada elegido.
    final hint = widget.maxPictos == 1
        ? 'Pulsa el pictograma que quieras'
        : 'Pulsa los pictogramas que quieras añadir';

    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera.
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Pictogramas',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: widget.simple
                      ? Builder(
                          builder: (inner) => PictoLabel(
                            picto: UiPictos.ready,
                            text: 'Listo',
                            pictoSize: 40,
                            style: DefaultTextStyle.of(inner).style,
                          ),
                        )
                      : const Text('Listo'),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Lo elegido hasta ahora (alto fijo, para que el teclado no salte).
            SizedBox(
              height: 76,
              child: _selected.isEmpty
                  ? Center(
                      child: widget.simple
                          ? PictoLabel(
                              picto: UiPictos.add,
                              text: hint,
                              pictoSize: 48,
                              style: theme.textTheme.bodyLarge,
                            )
                          : Text(hint, style: theme.textTheme.bodyLarge),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _selected.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => _SelectedPicto(
                        picto: _selected[i],
                        onRemove: () => _removeAt(i),
                      ),
                    ),
            ),
            const SizedBox(height: 12),

            // El teclado ocupa el resto, sin scroll.
            Expanded(child: TaskPictoKeyboard(onPicked: _add)),
          ],
        ),
      ),
    );
  }
}

/// Imagen de un pictograma ya elegido, con indicador de carga y aviso si
/// falla. Es pública para poder usarla también en la tarjeta de actividad.
class PictoImage extends StatelessWidget {
  /// Pictograma que se dibuja.
  final Picto picto;
  /// Lado del cuadrado en píxeles; usa el tamaño intrínseco si es null.
  final double? size;

  /// Crea la imagen del pictograma con un tamaño opcional.
  const PictoImage({super.key, required this.picto, this.size});

  @override
  Widget build(BuildContext context) {
    return Image.network(
      picto.url,
      width: size,
      height: size,
      fit: BoxFit.contain,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
      errorBuilder: (_, __, ___) =>
          Icon(Icons.broken_image_outlined, size: size),
    );
  }
}

// endregion

// region Selector de plan B

// Lista de los planes B del tutor para asociar uno a la actividad. "Sin plan B"
// quita el que hubiera.
class _PlanBPicker extends StatelessWidget {
  final List<PlanB> plans;
  final int? selectedId;
  final bool loading;
  final String? error;
  final bool enabled;
  final ValueChanged<int?> onChanged;
  final VoidCallback onCreate;
  final VoidCallback onRetry;

  const _PlanBPicker({
    required this.plans,
    required this.selectedId,
    required this.loading,
    required this.error,
    required this.enabled,
    required this.onChanged,
    required this.onCreate,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // El plan de la actividad puede ser de otro tutor: no está en la lista,
    // pero se muestra marcado para no perderlo al guardar.
    final foreignPlan =
        selectedId != null && !plans.any((p) => p.id == selectedId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text('Plan B (opcional)', style: text.titleMedium),
        ),
        const SizedBox(height: 8),
        if (loading)
          const LinearProgressIndicator()
        else ...[
          if (error != null)
            Row(
              children: [
                Expanded(child: Text(error!, style: text.bodyLarge)),
                TextButton(onPressed: onRetry, child: const Text('Reintentar')),
              ],
            )
          else if (plans.isEmpty && !foreignPlan)
            Text('Todavía no tienes planes B.', style: text.bodyLarge),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Sin plan B'),
                selected: selectedId == null,
                onSelected: enabled ? (_) => onChanged(null) : null,
              ),
              for (final plan in plans)
                ChoiceChip(
                  label: Text(plan.nombre),
                  selected: selectedId == plan.id,
                  onSelected: enabled ? (_) => onChanged(plan.id) : null,
                ),
              if (foreignPlan)
                const ChoiceChip(
                  label: Text('Plan B asignado'),
                  selected: true,
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: enabled ? onCreate : null,
            icon: const Icon(Icons.add),
            label: const Text('Crear plan B'),
          ),
        ],
      ],
    );
  }
}

// endregion