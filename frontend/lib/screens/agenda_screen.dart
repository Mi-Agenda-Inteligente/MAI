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
import '../widgets/ui_pictos.dart';
import 'activity_form_screen.dart';
import 'dining_room_classes_screen.dart';
import 'menu_delivery_classes_screen.dart';

/// Agenda del alumno. En la vista de alumno se abre desde la barra de abajo
/// (StudentShell) con una ruta para cada pestaña:
///  - HOY (/agenda): el día de hoy dividido en franjas de media hora.
///  - SEMANA (/week): un día cada vez (Lunes, Martes...), con flechas para
///    pasar de un día al siguiente.
/// También puede abrirla un tutor para consultar la agenda de un alumno
/// concreto (pasando `studentId` y `studentName`), pudiendo alternar entre
/// Hoy y Semana y crearle tareas en los huecos libres.
/// En la vista de alumno, el botón "Añadir actividad" (solo para alumnos
/// "Capaces") pasa al modo AÑADIR (?mode=add en la ruta): cada franja vacía
/// tiene un hueco "Añadir actividad" que abre el formulario sencillo con el
/// día y la hora de ese hueco.
/// No tiene scroll: las franjas se ven de pocas en pocas y las flechas de
/// arriba y abajo suben y bajan por las horas del día, de franja en franja.
/// Cada actividad lleva a su lado tres botones: marcarla como hecha,
/// editarla o descartarla (salvo si es una tarea de clase, que solo se puede
/// ver y, en vista de tutor, descartar).
class AgendaScreen extends StatefulWidget {
  /// false = pestaña Hoy; true = pestaña Semana (valor inicial).
  final bool week;

  /// true = modo Añadir (solo si el alumno es Capaz). Lo manda la ruta con
  /// ?mode=add.
  final bool adding;

  /// Si viene, se muestra la agenda de este alumno (vista de tutor). Si no,
  /// la del usuario que ha iniciado sesión (vista de alumno).
  final String? studentId;

  /// Nombre del alumno cuando lo consulta un tutor.
  final String? studentName;

  /// Crea la pantalla de agenda en modo Hoy o Semana, opcionalmente para un alumno concreto.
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

// region Datos de la rejilla

// Minutos de cada franja y franjas que tiene un día (24 h / 30 min = 48).
const _slotMinutes = 30;
const _slotsPerDay = 48;

// Alto mínimo de una franja. Con él se decide cuántas caben en pantalla.
const _minSlotHeight = 100.0;

// Ancho máximo del contenido centrado (para calcular el hueco de la esquina).
const _contentMaxWidth = 720.0;

// Parte de una actividad que cae dentro del día que se está viendo. Una
// actividad de varios días tiene un trozo en cada uno.
class _Segment {
  final Activity activity;

  // Minutos desde las 00:00 del día en el que empieza y acaba el trozo.
  final int start;
  final int end;

  // Columna en la que se dibuja (si dos actividades se solapan, van una al
  // lado de la otra).
  int column = 0;

  _Segment(this.activity, this.start, this.end);
}

// endregion

class _AgendaScreenState extends State<AgendaScreen>
    with WidgetsBindingObserver {
  // region Estado

  // Actividades individuales y tareas de clase del alumno.
  List<Activity> _activities = [];

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _error;

  // Aviso fijo cuando falla marcar como hecha o descartar (null = sin aviso).
  // No desaparece solo: se quita con el botón "Entendido".
  String? _actionError;

  // Modo Semana activo. En vista de alumno sigue `widget.week`; en vista de
  // tutor permite alternar entre Hoy y Semana sin salir de la agenda del
  // alumno.
  late bool _weekMode;

  bool get _week => _tutorView ? _weekMode : widget.week;

  // ¿La está consultando un tutor sobre un alumno concreto?
  bool get _tutorView => widget.studentId != null;

  // Modo añadir activado cuando la está viendo un tutor.
  bool _tutorAdding = false;

  // Modo añadir: se ven los huecos para crear actividades. En vista de tutor
  // depende de `_tutorAdding`; en vista de alumno, solo para "Capaces" si la
  // ruta lo pide.
  bool get _adding => _tutorView
      ? _tutorAdding
      : (widget.adding && context.read<Session>().isCapable);

  // Día que se ve en la pestaña Semana. En Hoy no se usa: siempre se enseña
  // el día de hoy, calculado en el momento.
  late DateTime _day;

  // Primera franja que se ve (0 = 00:00, 1 = 00:30...) y cuántas caben.
  int _firstSlot = 0;
  int _visible = 3;

  // Alumno del que se consultan las actividades.
  String? get _studentId =>
      widget.studentId ?? context.read<Session>().user?.id;

  // Hoy, sin hora.
  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  // Día que se está viendo: el elegido en la semana o el de hoy.
  DateTime get _shownDay => _week ? _day : _today;

  // Franja en la que estamos ahora mismo.
  int get _nowSlot {
    final now = DateTime.now();
    return (now.hour * 60 + now.minute) ~/ _slotMinutes;
  }

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _weekMode = widget.week;
    _day = _today;
    // Se empieza viendo la franja actual.
    _firstSlot = _nowSlot;
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Al volver a la app (por ejemplo, de un día para otro) se recalcula qué
  // día es y se recargan las actividades.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
      _load();
    }
  }

  // endregion

  // region Carga de datos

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
                if (cid != null &&
                    cname != null &&
                    classNames.contains(cname)) {
                  classIds.add(cid);
                }
              }
            } on ApiException catch (e) {
              // Si GET /class da 403 al alumno, buscamos los IDs de clase
              // probando GET /class/{cid}/act (que devuelve 200 solo en sus clases
              // y 403/404 en el resto).
              if (e.statusCode == 403) {
                for (
                  var cid = 1;
                  cid <= 30 && classIds.length < classNames.length;
                  cid++
                ) {
                  try {
                    final rawClassActs = await api.getClassActivities(cid);
                    classIds.add(cid);
                    for (final item in rawClassActs) {
                      final act = Activity.fromJson(
                        item as Map<String, dynamic>,
                      ).copyWith(classId: cid);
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
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } catch (_) {
      // Datos que no tienen el formato esperado.
      if (!mounted) return;
      setState(() => _error = 'No he podido leer las actividades.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // endregion

  // region Actividades de un día

  // Fecha y hora de un día y un texto "08:30".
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

  // Trozos de actividad que caen en [day], con su columna ya asignada. Las
  // actividades completadas no salen: tienen su propia pestaña.
  List<_Segment> _segmentsFor(DateTime day) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = DateTime(day.year, day.month, day.day + 1);
    final result = <_Segment>[];

    for (final a in _activities) {
      if (a.done) continue;
      final start = _at(a.startDate, a.start);
      var end = _at(a.endDate, a.end);
      // Si el fin no es posterior al inicio, se dibuja una franja.
      if (!end.isAfter(start)) {
        end = start.add(const Duration(minutes: _slotMinutes));
      }
      // No toca este día.
      if (!start.isBefore(dayEnd) || !end.isAfter(dayStart)) continue;

      final s = start.isBefore(dayStart)
          ? 0
          : start.difference(dayStart).inMinutes;
      final e = end.isAfter(dayEnd) ? 1440 : end.difference(dayStart).inMinutes;
      result.add(_Segment(a, s, e));
    }

    // Orden por inicio y reparto en columnas: cada actividad va en la primera
    // columna que ya esté libre.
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

  // ¿Hay alguna actividad en la franja que empieza en el minuto [slotStart]
  // (minutos desde las 00:00)? Si no, la franja está libre para añadir.
  bool _slotTaken(List<_Segment> segments, int slotStart) {
    final slotEnd = slotStart + _slotMinutes;
    return segments.any((s) => s.end > slotStart && s.start < slotEnd);
  }

  // endregion

  // region Acciones

  // Pasa al modo añadir (huecos) en la misma pestaña: cambia la ruta, no hace
  // falta recargar nada.
  void _goAdd() => context.go(_week ? '/week?mode=add' : '/agenda?mode=add');

  // Sale del modo añadir y vuelve a la misma pestaña normal.
  void _exitAdd() {
    if (_tutorView) {
      setState(() => _tutorAdding = false);
      return;
    }
    context.go(_week ? '/week' : '/agenda');
  }

  // Activa el modo añadir en la vista de tutor.
  void _enterTutorAdd() => setState(() => _tutorAdding = true);

  // Cambia entre Hoy y Semana en la vista de tutor.
  void _setTutorWeek(bool week) => setState(() {
    _weekMode = week;
    if (week) _day = _today;
  });

  // Flecha de la izquierda (-1) o de la derecha (+1) en la pestaña Semana.
  void _moveDay(int delta) =>
      setState(() => _day = DateTime(_day.year, _day.month, _day.day + delta));

  // Flechas de arriba (-1) y de abajo (+1): suben o bajan una franja.
  void _page(int direction) => setState(() {
    _firstSlot = (_firstSlot + direction).clamp(0, _slotsPerDay - _visible);
  });

  // Pulsar un hueco libre: abre el formulario con el día y la hora de ese
  // hueco. Al volver se recarga.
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
    // Si el hueco es el de las 23:30, DateTime pasa solo al día siguiente.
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

  // endregion

  // region Acciones sobre una actividad

  // Abre la pantalla de comedor para anotar los menús por clase.
  Future<void> _openDiningRoom(Activity activity) async {
    final studentId = _studentId;
    if (studentId == null) return;

    final completed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            DiningRoomClassesScreen(studentId: studentId, activity: activity),
      ),
    );

    if (completed == true && mounted) {
      await _load();
    }
  }

  // Abre la pantalla de reparto de menú mensual para marcar entregas por clase.
  Future<void> _openMenuDelivery(Activity activity) async {
    final studentId = _studentId;
    if (studentId == null) return;

    final completed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            MenuDeliveryClassesScreen(studentId: studentId, activity: activity),
      ),
    );

    if (completed == true && mounted) {
      await _load();
    }
  }

  // Marca la actividad como hecha en la API (POST .../completa) y solo la deja
  // marcada si la API lo confirma (HU-23). Antes pregunta "¿Has terminado esta
  // tarea?" y, al guardar, sale el "¡Bien hecho!" (con confeti si el alumno
  // lo tiene activado). La actividad deja de verse en la agenda y pasa a la
  // pestaña "Completadas".
  Future<void> _markDone(Activity activity) async {
    // Seguridad extra: las tareas de clase no tienen endpoint para completarse.
    if (activity.isClassTask) return;

    final confirmed = await askStudentToComplete(context);
    if (!confirmed || !mounted) return;
    // Un intento nuevo quita el aviso del fallo anterior.
    if (_actionError != null) setState(() => _actionError = null);

    final studentId = _studentId;
    if (studentId == null) return;
    // Se guarda la sesión antes del await para no usar el context después.
    final session = context.read<Session>();

    // Se mira si tiene el confeti a la vez que se guarda, para no retrasar el
    // "¡Bien hecho!".
    final confettiFuture = _confettiEnabled(session, studentId);

    try {
      final data = await session.api.setActivityCompletion(
        studentId,
        activity.id,
        done: true,
      );
      if (!mounted) return;
      // La API devuelve la actividad ya actualizada: se usa su estado.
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
    } catch (e) {
      _showUnexpectedError(e);
    }
  }

  // ¿Tiene el alumno el confeti activado? Se lee de sus opciones de
  // personalización. Si no hay dato o falla la consulta, se deja desactivado:
  // un fallo aquí no debe estropear el "¡Bien hecho!".
  Future<bool> _confettiEnabled(Session session, String studentId) async {
    try {
      final data = await session.api.getUser(studentId);
      return personalizationFromApi(data)[confettiKey] ?? false;
    } catch (e) {
      debugPrint('No he podido leer la opción de confeti: $e');
      return false;
    }
  }

  // Abre el formulario con la actividad ya rellena para editarla. Si se
  // guardó, el formulario devuelve true y aquí se recarga la agenda.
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

  // Pregunta (con los dos avisos grandes del alumno) y borra la actividad en
  // la API (DELETE). Solo desaparece de la agenda si la API confirma el
  // borrado. OJO: la API solo deja borrar al alumno si tiene la
  // independencia en "Capaz"; si no, avisará del motivo.
  Future<void> _discard(Activity activity) async {
    // Seguridad extra: solo el profesor puede eliminar tareas de clase.
    if (activity.isClassTask && !_tutorView) return;

    final ok = await askStudentToDiscard(context);
    if (!ok || !mounted) return;
    // Un intento nuevo quita el aviso del fallo anterior.
    if (_actionError != null) setState(() => _actionError = null);

    final studentId = _studentId;
    if (studentId == null) return;
    final session = context.read<Session>();

    try {
      if (activity.isClassTask) {
        await session.api.deleteClassActivity(activity.classId!, activity.id);
      } else {
        await session.api.deleteActivity(studentId, activity.id);
      }
      if (!mounted) return;
      setState(() => _activities.removeWhere((a) => a.id == activity.id));
      // Sin aviso de "eliminada": la actividad desaparece de la agenda.
    } on ApiException catch (e) {
      _showError(e, session);
    } catch (e) {
      _showUnexpectedError(e);
    }
  }

  // Guarda el motivo de un fallo para enseñarlo como aviso fijo sobre la
  // rejilla. La actividad se queda como estaba. Si la sesión caducó no se
  // avisa: se cierra y el router vuelve al login.
  void _showError(ApiException e, Session session) {
    if (!mounted) return;
    if (e.isUnauthorized) {
      session.logout();
      return;
    }
    setState(() => _actionError = e.message);
  }

  // Fallo que no viene de la API (por ejemplo, sin conexión).
  void _showUnexpectedError(Object e) {
    debugPrint('Error inesperado en la agenda: $e');
    if (!mounted) return;
    setState(() => _actionError = 'No ha funcionado. Inténtalo otra vez.');
  }

  // Quita el aviso fijo de error.
  void _dismissError() => setState(() => _actionError = null);

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final showText = _tutorView ? true : session.showText;
    // En vista de tutor o administradora no se muestran pictogramas.
    final showPictos = _tutorView ? false : session.showPictograms;
    final buttons = _buildButtons(showText: showText, showPictos: showPictos);

    // En el modo añadir, el gesto de volver sale del modo (no de la agenda).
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
              final showPet = !_tutorView;
              // Si hay sitio, la mascota va en la esquina de la ventana.
              final roomy = showPet && sideSpace >= 100;
              final cornerSize = (sideSpace - 8).clamp(100.0, 140.0).toDouble();

              return Stack(
                children: [
                  Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _contentMaxWidth,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                        child: Column(
                          children: [
                            // Pantalla estrecha: la mascota ocupa su fila.
                            if (showPet && !roomy) ...[
                              const Align(
                                alignment: Alignment.centerRight,
                                child: Pet(size: 72),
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
                            if (_actionError != null) ...[
                              _buildErrorBanner(
                                showText: showText,
                                showPictos: showPictos,
                              ),
                              const SizedBox(height: 8),
                            ],
                            _buildArrow(up: true, enabled: _firstSlot > 0),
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
                    Positioned(top: 8, right: 16, child: Pet(size: cornerSize)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // Selector entre vista de Hoy y vista de Semana cuando lo consulta un tutor.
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

  // Cabecera: "HOY" o, en la semana, el día con sus flechas. Si lo ve un
  // tutor, indica también el alumno. Incluye pictograma de ARASAAC.
  Widget _buildHeader({required bool showText, required bool showPictos}) {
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

    // La semana en la que estamos, de lunes a domingo.
    final monday = DateTime(
      _day.year,
      _day.month,
      _day.day - (_day.weekday - 1),
    );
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

  // Aviso fijo de error: sale sobre la rejilla y no se quita solo; se quita
  // con el botón "Entendido". Los lectores de pantalla lo anuncian al salir.
  Widget _buildErrorBanner({required bool showText, required bool showPictos}) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (showPictos) ...[
                    TaskPictoImage(UiPictos.problem, size: 40),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      _actionError!,
                      style: text.titleMedium?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildButton(
                label: 'Entendido',
                picto: UiPictos.done,
                onPressed: _dismissError,
                showText: showText,
                showPictos: showPictos,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Flecha de arriba o de abajo para moverse por las horas del día.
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

  // Texto de una franja: 0 -> "00:00", 1 -> "00:30", 2 -> "01:00"...
  String _slotLabel(int slot) {
    final minutes = slot * _slotMinutes;
    final h = (minutes ~/ 60).toString().padLeft(2, '0');
    final m = (minutes % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  // Rejilla de franjas con las actividades colocadas donde les toca.
  Widget _buildGrid({required bool showText, required bool showPictos}) {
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
        // Cuántas franjas caben, de 1 a 4, y lo que mide cada una.
        final visible = (constraints.maxHeight / _minSlotHeight).floor().clamp(
          1,
          4,
        );
        final slotH = constraints.maxHeight / visible;
        final first = _firstSlot.clamp(0, _slotsPerDay - visible);

        // Si ha cambiado lo que cabe, se guarda para las flechas (después de
        // dibujar, para no cambiar el estado mientras se dibuja).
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
        final columnWidth = (constraints.maxWidth - labelWidth - gap) / columns;

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            // Línea y hora de cada franja.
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

            // Huecos para añadir (solo en el modo añadir): uno por cada
            // franja libre. Van debajo de las actividades.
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

            // Actividades: cada una ocupa de su hora de inicio a la de fin,
            // con sus botones al lado.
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
                    onAnnotate: seg.activity.isDiningRoomTask
                        ? () => _openDiningRoom(seg.activity)
                        : (seg.activity.isCenterTask &&
                              seg.activity.title.toLowerCase().trim() ==
                                  'repartir menú mensual')
                        ? () => _openMenuDelivery(seg.activity)
                        : null,
                    // Plan B (naranja): solo lo ve el alumno, y solo si la
                    // actividad tiene uno.
                    onPlanB: (!_tutorView && seg.activity.planId != null)
                        ? () => context.push(
                            '/activities/planb/${seg.activity.planId}',
                          )
                        : null,
                    onDone: seg.activity.isClassTask
                        ? null
                        : () => _markDone(seg.activity),
                    onEdit:
                        (seg.activity.isClassTask || seg.activity.isCenterTask)
                        ? null
                        : () => _editActivity(seg.activity),
                    onDiscard:
                        ((seg.activity.isClassTask ||
                                seg.activity.isCenterTask) &&
                            !_tutorView)
                        ? null
                        : () => _discard(seg.activity),
                  ),
                ),
          ],
        );
      },
    );
  }

  // El botón de abajo, según el modo. En vista de tutor permite activar o
  // cerrar el modo añadir; en vista de alumno requiere ser "Capaz".
  List<Widget> _buildButtons({
    required bool showText,
    required bool showPictos,
  }) {
    if (_tutorView) {
      if (_tutorAdding) {
        return [
          _buildButton(
            label: 'Terminar de añadir',
            picto: UiPictos.finish,
            onPressed: _exitAdd,
            showText: showText,
            showPictos: showPictos,
          ),
        ];
      }
      return [
        _buildButton(
          label: _week ? 'Añadir actividades' : 'Añadir actividad',
          picto: UiPictos.add,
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
          picto: UiPictos.finish,
          onPressed: _exitAdd,
          showText: showText,
          showPictos: showPictos,
        ),
      ];
    }
    return [
      _buildButton(
        label: _week ? 'Añadir actividades' : 'Añadir actividad',
        picto: UiPictos.add,
        onPressed: _goAdd,
        showText: showText,
        showPictos: showPictos,
      ),
    ];
  }

  // Botón grande, a todo lo ancho (64 px de alto).
  Widget _buildButton({
    required String label,
    required TaskPicto picto,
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
          if (showPictos) TaskPictoImage(picto, size: 34),
          if (showPictos && (showText || !showPictos))
            const SizedBox(width: 10),
          if (showText || !showPictos) Text(label),
        ],
      ),
    );
  }

  // endregion
}

// region Hueco para añadir

// Hueco de una franja libre en el modo añadir: un recuadro pastel con un
// pictograma de ARASAAC y/o "Añadir actividad". Al pulsarlo se abre el
// formulario con esa hora.
class _AddSlotButton extends StatelessWidget {
  // Hora de la franja ("10:30"), para los lectores de pantalla.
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
                if (showPictos) const TaskPictoImage(UiPictos.add, size: 32),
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

// endregion

// region Actividad en la rejilla

// Recuadro de una actividad dentro de la rejilla: su pictograma a la
// izquierda, el título centrado en medio y, a la derecha, sus botones de
// acción: anotar (si es comedor), hecha (verde) y, si no es tarea de clase,
// editar y descartar.
class _ActivityBlock extends StatelessWidget {
  final Activity activity;
  final bool showText;
  final bool showPictograms;
  final VoidCallback? onAnnotate;
  final VoidCallback? onPlanB;
  final VoidCallback? onDone;
  final VoidCallback? onEdit;
  final VoidCallback? onDiscard;

  const _ActivityBlock({
    required this.activity,
    required this.showText,
    required this.showPictograms,
    this.onAnnotate,
    this.onPlanB,
    this.onDone,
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
    final isCenterTask = activity.isCenterTask;
    final spokenLabel = activity.title.isNotEmpty
        ? activity.title
        : 'Actividad';
    final spokenClass = isClassTask
        ? '. Tarea de clase'
        : (isCenterTask ? '. Tarea del centro' : '');

    final cardColor = isCenterTask
        ? const Color(0xFFFFE082)
        : scheme.primaryContainer;

    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Material(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.hardEdge,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // El pictograma crece hasta 56 px, pero nunca más que el hueco.
              final maxPicto = math.min(56.0, constraints.maxHeight);
              // Los botones, hasta 48 px, tampoco más que el hueco.
              final maxButton = math.min(48.0, constraints.maxHeight);

              // region Ajuste al ancho (móvil)
              // Con plan B puede haber hasta cuatro botones. Si no caben en
              // una fila, el título se queda sin sitio y el último botón se
              // corta. Reparto:
              //  - Pantalla ancha: una sola fila, como siempre.
              //  - Pantalla estrecha con 3-4 botones y altura suficiente:
              //    cuadrícula de 2 columnas (2 + 2), que ocupa poco ancho y
              //    deja sitio al pictograma y al título.
              //  - Si no hay altura para dos filas: una fila donde se
              //    encogen los botones y, si hace falta, el pictograma.
              const btnGap = 4.0;
              final actionCount = [onPlanB, onDone, onEdit, onDiscard]
                  .where((a) => a != null)
                  .length;
              final hasTitleArea = hasText || needsTextFallback || isClassTask;
              final hasLead = hasPicto || needsDefaultPicto;
              final minButton = math.min(36.0, maxButton);
              final comfyButton = math.min(44.0, maxButton);
              final gapsWidth =
              actionCount > 1 ? (actionCount - 1) * btnGap : 0.0;
              final width = constraints.maxWidth;
              // Ancho reservado: mínimo del título, hueco de 8 px y, si lo
              // hay, el botón "Anotar" (medida aproximada).
              final reserved = (hasTitleArea ? 80.0 : 0.0) +
                  8 +
                  (onAnnotate != null ? (showText ? 128.0 : 72.0) : 0.0);

              var leadSize = hasLead ? maxPicto : 0.0;
              var buttonSize = maxButton;
              var useGrid = false;

              if (actionCount > 0) {
                double rowRoom() =>
                    width -
                        reserved -
                        gapsWidth -
                        (leadSize > 0 ? leadSize + 8 : 0);
                double fitRow() => math.min(maxButton, rowRoom() / actionCount);

                final canGrid = actionCount >= 3 &&
                    constraints.maxHeight >= 2 * minButton + btnGap;

                if (canGrid && fitRow() < comfyButton) {
                  // Cuadrícula de 2 columnas.
                  useGrid = true;
                  buttonSize = math.min(
                    maxButton,
                    (constraints.maxHeight - btnGap) / 2,
                  );
                  final gridWidth = 2 * buttonSize + btnGap;
                  if (hasLead) {
                    leadSize = math.min(maxPicto, width - reserved - gridWidth - 8);
                    if (leadSize < 32) leadSize = 0;
                  }
                } else {
                  // Una fila: primero se encogen los botones, luego el
                  // pictograma y, como último recurso, se quita.
                  buttonSize = fitRow();
                  if (buttonSize < minButton && leadSize > 0) {
                    leadSize = math.min(leadSize, 32.0);
                    buttonSize = fitRow();
                  }
                  if (buttonSize < minButton && leadSize > 0) {
                    leadSize = 0;
                    buttonSize = fitRow();
                  }
                  buttonSize = math.max(buttonSize, minButton);
                }
              }

              final showLead = leadSize > 0;
              final pictoSize = showLead ? leadSize : maxPicto;

              // Bloque estrecho (móvil o actividades a la vez): título
              // arriba y botones debajo, escalados para que siempre quepan.
              final narrow = constraints.maxWidth <
                  (onAnnotate != null ? 368 : 240);
              if (narrow) buttonSize = 44;

              // Botones de acción, en el orden en que se ven.
              final actionButtons = <Widget>[
                // Plan B: botón naranja con exclamación.
                if (onPlanB != null)
                  _ActionButton(
                    tooltip: 'Ver plan B',
                    icon: Icons.priority_high,
                    size: buttonSize,
                    background: const Color(0xFFFF9800),
                    foreground: Colors.black,
                    onPressed: onPlanB!,
                  ),
                // Hecha (verde, como el "Confirmar" de los avisos).
                if (onDone != null)
                  _ActionButton(
                    tooltip: 'Hecha',
                    icon: Icons.check,
                    size: buttonSize,
                    background: completedGreen,
                    foreground: Colors.black,
                    onPressed: onDone!,
                  ),
                // Editar.
                if (onEdit != null)
                  _ActionButton(
                    tooltip: 'Editar',
                    icon: Icons.edit,
                    size: buttonSize,
                    background: scheme.secondaryContainer,
                    foreground: scheme.onSecondaryContainer,
                    onPressed: onEdit!,
                  ),
                // Para los alumnos no se dice "eliminar", sino "descartar".
                if (onDiscard != null)
                  _ActionButton(
                    tooltip: 'Descartar',
                    icon: Icons.close,
                    size: buttonSize,
                    background: scheme.secondaryContainer,
                    foreground: scheme.onSecondaryContainer,
                    onPressed: onDiscard!,
                  ),
              ];
              // endregion

              if (narrow) {
                final title = hasText
                    ? activity.title
                    : (needsTextFallback ? 'Actividad' : null);
                final Widget? picto = !hasLead
                    ? null
                    : (hasPicto
                          ? Image.network(
                              TaskPicto.urlFor(activity.titlePictos.first),
                              fit: BoxFit.contain,
                            )
                          : const FittedBox(
                              child: TaskPictoImage(
                                TaskPicto('Actividad', search: 'tarea'),
                                size: 56,
                              ),
                            ));
                final buttons = <Widget>[
                  if (onAnnotate != null)
                    _ActionButton(
                      tooltip: 'Anotar',
                      icon: Icons.edit_note,
                      size: buttonSize,
                      background: const Color(0xFF004D5E),
                      foreground: Colors.white,
                      onPressed: onAnnotate!,
                    ),
                  ...actionButtons,
                ];

                return Column(
                  children: [
                    Expanded(
                      child: Semantics(
                        label:
                            '${activity.start}. $spokenLabel$spokenClass',
                        excludeSemantics: true,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (picto != null)
                              Flexible(child: SizedBox(height: 40, child: picto)),
                            if (title != null)
                              Flexible(
                                child: Text(
                                  title,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: text.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (buttons.isNotEmpty)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: constraints.maxHeight * 0.6,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < buttons.length; i++) ...[
                                if (i > 0) const SizedBox(width: btnGap),
                                buttons[i],
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              }

              return Row(
                children: [
                  if (showLead && hasPicto) ...[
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
                  ] else if (showLead && needsDefaultPicto) ...[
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

                  if (onAnnotate != null) ...[
                    FilledButton(
                      onPressed: onAnnotate,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF004D5E),
                        foregroundColor: Colors.white,
                        minimumSize: Size(0, buttonSize),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: PictoLabel(
                        picto: UiPictos.edit,
                        text: 'Anotar',
                        pictoSize: buttonSize * 0.65,
                        gap: 8,
                        showText: showText,
                        showPictos: showPictograms,
                        style: text.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],

                  if (useGrid)
                  // Cuadrícula de 2 columnas (2 + 2 botones).
                    SizedBox(
                      width: 2 * buttonSize + btnGap,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: btnGap,
                        runSpacing: btnGap,
                        children: actionButtons,
                      ),
                    )
                  else
                    for (var i = 0; i < actionButtons.length; i++) ...[
                      if (i > 0) const SizedBox(width: btnGap),
                      actionButtons[i],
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

// Botón cuadrado con un icono para las acciones de una actividad (hecha,
// editar, descartar). Van siempre con icono, sin pictograma. El tooltip es
// también lo que leen los lectores de pantalla.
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

// endregion