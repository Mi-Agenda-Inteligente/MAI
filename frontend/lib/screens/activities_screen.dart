import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../models/activity.dart';
import '../state/session.dart';
import 'activity_form_screen.dart';
import 'dining_room_classes_screen.dart';
import '../widgets/back_button.dart';
import '../widgets/complete_activity_dialogs.dart';
import '../widgets/discard_activity_dialogs.dart';
import '../widgets/task_pictos.dart';
import '../widgets/ui_pictos.dart';
import '../utils/class_utils.dart';

/// Actividades de un alumno. La ve el propio alumno (sin parámetros) o un
/// tutor/administradora (con el id y el nombre del alumno).
class ActivitiesScreen extends StatefulWidget {
  /// Alumno del que se muestran las actividades. Si no viene, se usa el
  /// usuario que ha iniciado sesión (vista del alumno).
  final String? studentId;

  /// Si viene, es la vista de tutor/administradora (alineada a la izquierda).
  final String? studentName;

  /// Crea la pantalla de actividades para el alumno o para un tutor.
  const ActivitiesScreen({super.key, this.studentId, this.studentName});

  @override
  State<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends State<ActivitiesScreen>
    with SingleTickerProviderStateMixin {
  // region Estado

  // Pestañas de la vista del alumno: 0 = actuales, 1 = completadas.
  late final TabController _tabs = TabController(length: 2, vsync: this);

  // Pestaña que se está mostrando (para redibujar solo cuando cambia).
  int _shownTab = 0;

  // Actividades cargadas de la API, ordenadas por fecha y hora.
  List<Activity> _activities = [];

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _error;

  // Aviso fijo cuando falla marcar como hecha o eliminar (null = sin aviso).
  // No desaparece solo: se quita con el botón "Entendido".
  String? _actionError;

  final _scroll = ScrollController();

  // Sirve para medir lo que ocupa una tarjeta.
  final _firstCardKey = GlobalKey();

  /// ¿Queda contenido por ver más abajo? Controla el aviso de "más actividades".
  bool _moreBelow = false;

  // Alumno del que se piden las actividades: el de la ruta o, si no hay,
  // el usuario que ha entrado.
  String? get _studentId =>
      widget.studentId ?? context.read<Session>().user?.id;

  // ¿Es la vista del propio alumno? (La de tutor/administradora lleva nombre.)
  bool get _studentView => widget.studentName == null;

  // Actividades que se enseñan en la lista de "actuales". El alumno solo ve
  // las pendientes: al marcar una como hecha pasa a la pestaña "Tareas
  // completadas" (HU-23, CA-02). Tutor y administradora ven todas.
  List<Activity> get _visibleActivities =>
      _studentView ? _activities.where((a) => !a.done).toList() : _activities;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateMoreBelow);
    _tabs.addListener(_onTabChanged);
    _load();
    // Comprueba el estado inicial, cuando ya se ha dibujado la pantalla.
    _updateMoreBelow();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // Al cambiar de pestaña se redibuja y se vuelve arriba del todo.
  void _onTabChanged() {
    if (_tabs.index == _shownTab) return;
    _shownTab = _tabs.index;
    setState(() {});
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _updateMoreBelow();
  }

  // endregion

  // region Carga de datos

  // Pide las actividades individuales (GET /alum/{id}/act) y las de las clases
  // del alumno (GET /class/{id}/act) y las ordena por fecha y hora.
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
      final rawStudentActs = await api.getActivities(id);
      final byId = <int, Activity>{};
      for (final item in rawStudentActs) {
        final act = Activity.fromJson(item);
        byId[act.id] = act;
      }

      // 2. Clases en las que está matriculado el alumno.
      List<String> studentClassNames;
      if (_studentView && session.user != null) {
        studentClassNames = session.user!.classes;
      } else {
        final userData = await api.getUser(id);
        final rawClasses = userData['classes'];
        studentClassNames = rawClasses is List
            ? rawClasses.map((e) => e.toString().trim()).toList()
            : const [];
      }

      // 3. Si tiene clases, cruzamos por nombre para sacar su id y pedir sus tareas.
      if (studentClassNames.isNotEmpty) {
        final targetKeys = studentClassNames
            .map(classKey)
            .where((k) => k.isNotEmpty)
            .toSet();

        if (targetKeys.isNotEmpty) {
          final allClasses = await api.getClasses();
          for (final c in allClasses) {
            final name = (c['nombre'] as String?) ?? '';
            if (targetKeys.contains(classKey(name))) {
              final classId = (c['id'] as num).toInt();
              final rawClassActs = await api.getClassActivities(classId);
              for (final item in rawClassActs) {
                final act = Activity.fromJson(item as Map<String, dynamic>)
                    .copyWith(classId: classId);
                byId.putIfAbsent(act.id, () => act);
              }
            }
          }
        }
      }

      final merged = byId.values.toList()..sort();
      if (!mounted) return;
      setState(() => _activities = merged);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Actividades con formato inesperado: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido leer las actividades.');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _updateMoreBelow();
      }
    }
  }

  // endregion

  // region Scroll

  /// Mira si falta contenido por ver. Se llama al hacer scroll y cuando
  /// cambia el tamaño del contenido (por ejemplo, al borrar una actividad).
  void _updateMoreBelow() {
    // Se hace después del frame para no cambiar el estado mientras se dibuja.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final pos = _scroll.position;
      final more = pos.maxScrollExtent - pos.pixels > 8;
      if (more != _moreBelow) setState(() => _moreBelow = more);
    });
  }

  /// Baja una tarjeta cada vez (su altura + la separación), con una
  /// animación suave. Así aparece la siguiente actividad completa.
  void _scrollDown() {
    final pos = _scroll.position;
    final box = _firstCardKey.currentContext?.findRenderObject() as RenderBox?;
    // Altura de una tarjeta + los 36 px de separación entre tarjetas.
    // Si no se puede medir, usa una altura de 264 px.
    final step = (box?.size.height ?? 264) + 36;
    _scroll.animateTo(
      (pos.pixels + step).clamp(0, pos.maxScrollExtent),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeInOut,
    );
  }

  // endregion

  // region Acciones

  // Abre la pantalla de comedor para anotar los menús por clase.
  Future<void> _openDiningRoom(Activity activity) async {
    final id = _studentId;
    if (id == null) return;

    final completed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            DiningRoomClassesScreen(studentId: id, activity: activity),
      ),
    );

    if (completed == true && mounted) {
      await _load();
    }
  }

  // Marca la actividad como hecha en la API (POST .../completa) y la deja
  // marcada en la lista solo si la API lo confirma (HU-23).
  // - Alumno: antes pregunta "¿Has terminado esta tarea?" y, al guardar,
  //   sale el "¡Bien hecho!" con confeti. La tarea pasa a "Tareas completadas".
  // - Tutor/administradora: se marca directamente y sale un aviso pequeño.
  Future<void> _markDone(Activity activity) async {
    final studentView = _studentView;

    // Alumno: primero se pide confirmación.
    if (studentView) {
      final confirmed = await askStudentToComplete(context);
      if (!confirmed || !mounted) return;
    }

    // Un intento nuevo quita el aviso del fallo anterior.
    if (_actionError != null) setState(() => _actionError = null);

    final studentId = _studentId;
    if (studentId == null) return;
    // Se guarda la sesión antes del await para no usar el context después.
    final session = context.read<Session>();

    // Alumno: se mira si tiene el confeti activado a la vez que se guarda, para
    // no retrasar el "¡Bien hecho!".
    final confettiFuture = studentView
        ? _confettiEnabled(session, studentId)
        : null;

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

      if (studentView) {
        final confetti = await confettiFuture!;
        if (!mounted) return;
        debugPrint(
          'CONFETI 3) confeti=$confetti, animaciones desactivadas='
          '${MediaQuery.disableAnimationsOf(context)}',
        );
        await showCelebration(context, confetti: confetti);
      } else {
        _showDoneSnackBar();
      }
    } on ApiException catch (e) {
      _showError(e, session);
    } catch (e) {
      _showUnexpectedError(e);
    }
  }

  // ¿Tiene el alumno el confeti activado? Se lee de sus opciones de
  // personalización. Si no hay dato (aún no lo ha elegido nadie, o falla la
  // consulta), se deja desactivado, que es el valor por defecto: un fallo aquí
  // no debe estropear el "¡Bien hecho!".
  Future<bool> _confettiEnabled(Session session, String studentId) async {
    try {
      final data = await session.api.getUser(studentId);
      // TODO: quitar estos debugPrint cuando se compruebe el confeti.
      debugPrint('CONFETI 2) getUser devuelve: $data');
      return personalizationFromApi(data)[confettiKey] ?? false;
    } catch (e) {
      debugPrint('No he podido leer la opción de confeti: $e');
      return false;
    }
  }

  // Aviso pequeño de "¡Bien hecho!" (vista de tutor/administradora).
  void _showDoneSnackBar() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF004D5E),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          duration: const Duration(seconds: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFFFD54F), width: 2),
          ),
          content: Semantics(
            liveRegion: true,
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFFFFD54F),
                  size: 36,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    '¡Bien hecho!',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }

  // Pide confirmación y borra la actividad en la API (DELETE). La tarjeta
  // solo desaparece de la lista si la API confirma el borrado.
  Future<void> _confirmDelete(Activity activity) async {
    // Vista del alumno: dos avisos grandes y con palabras sencillas
    // ("¿Descartamos esta tarea?" y "Ok, vamos a quitarla."). Vista de
    // tutor/administradora: el aviso de siempre.
    final bool? ok;
    if (_studentView) {
      ok = await askStudentToDiscard(context);
    } else {
      ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Seguro que quieres eliminar esta actividad?'),
          content: Text(activity.displayTitle),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Eliminar'),
            ),
          ],
        ),
      );
    }

    if (ok != true || !mounted) return;

    // Un intento nuevo quita el aviso del fallo anterior.
    if (_actionError != null) setState(() => _actionError = null);

    final studentId = _studentId;
    if (studentId == null) return;
    // Se guarda la sesión antes del await para no usar el context después.
    final session = context.read<Session>();

    try {
      await session.api.deleteActivity(studentId, activity.id);
      if (!mounted) return;
      // La API ya la ha borrado: ahora sí se quita de la lista.
      setState(() => _activities.removeWhere((a) => a.id == activity.id));

      // Aviso grande y visible de que se ha eliminado (rojo con letras
      // negras: el rojo claro da un contraste de 6:1 con el negro).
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
                  const Icon(
                    Icons.delete_rounded,
                    color: Colors.black,
                    size: 36,
                  ),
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
    } catch (e) {
      _showUnexpectedError(e);
    }
  }

  // Guarda el motivo de un fallo para enseñarlo como aviso fijo encima de la
  // lista. La actividad se queda como estaba. Si la sesión caducó no se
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
    debugPrint('Error inesperado en las actividades: $e');
    if (!mounted) return;
    setState(() => _actionError = 'No ha funcionado. Inténtalo otra vez.');
  }

  // Quita el aviso fijo de error.
  void _dismissError() => setState(() => _actionError = null);

  // Abre el formulario de alta (HU-31 y HU-25). Si se guardó una actividad,
  // el formulario devuelve true y aquí se recarga la lista.
  Future<void> _addActivity() async {
    final id = _studentId;
    if (id == null) return;
    final saved = await context.push<bool>(
      '/activities/form',
      extra: ActivityFormArgs(studentId: id),
    );
    if (saved == true && mounted) _load();
  }

  // Abre el formulario con la actividad ya rellena para modificarla. Si se
  // guardó, el formulario devuelve true y aquí se recarga la lista.
  Future<void> _editActivity(Activity activity) async {
    final id = _studentId;
    if (id == null) return;
    final saved = await context.push<bool>(
      '/activities/form',
      extra: ActivityFormArgs(studentId: id, activity: activity),
    );
    if (saved == true && mounted) _load();
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final staffView = widget.studentName != null;
    final background = theme.scaffoldBackgroundColor;

    // Pestaña "Tareas completadas" activa (solo existe en la vista del alumno).
    final showCompleted = !staffView && _tabs.index == 1;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: staffView
            ? AppBackButton(
                // El tutor vuelve a su inicio; la administradora, al listado.
                onPressed: () =>
                    context.go(session.isTutor ? '/tutor' : '/admin'),
              )
            : null,
        actions: [
          if (!staffView)
            TextButton(onPressed: session.logout, child: const Text('Salir')),
        ],
        // Pestañas del alumno: la activa lleva subrayado grueso y color.
        bottom: staffView
            ? null
            : TabBar(
                controller: _tabs,
                indicatorSize: TabBarIndicatorSize.tab,
                indicatorWeight: 5,
                indicatorColor: theme.colorScheme.primary,
                labelColor: theme.colorScheme.primary,
                unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                labelStyle: text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: text.titleMedium,
                dividerColor: theme.colorScheme.outlineVariant,
                tabs: const [
                  Tab(text: 'Tareas actuales'),
                  Tab(text: 'Tareas completadas'),
                ],
              ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Stack(
              children: [
                // Avisa cuando cambia el tamaño del contenido.
                NotificationListener<ScrollMetricsNotification>(
                  onNotification: (_) {
                    _updateMoreBelow();
                    return false;
                  },
                  // Barra de scroll siempre visible: primer indicio de que
                  // hay más contenido.
                  child: Scrollbar(
                    controller: _scroll,
                    thumbVisibility: true,
                    thickness: 8,
                    radius: const Radius.circular(8),
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(32, 32, 32, 48),
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            staffView
                                ? 'Actividades de ${widget.studentName}'
                                : showCompleted
                                ? '${session.displayName}, estas son tus tareas completadas:'
                                : '${session.displayName}, estas son tus actividades:',
                            style: text.headlineMedium,
                            textAlign: staffView
                                ? TextAlign.start
                                : TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 56),
                        // Aviso fijo si ha fallado marcar como hecha o eliminar.
                        if (_actionError != null) ...[
                          _buildErrorBanner(staffView),
                          const SizedBox(height: 24),
                        ],
                        // Cargando, error, vacío o las tarjetas.
                        ..._buildActivityList(staffView, showCompleted),
                        const SizedBox(height: 16),
                        // "Añadir" no sale en la pestaña de completadas.
                        if (!showCompleted)
                          Align(
                            alignment: staffView
                                ? Alignment.centerLeft
                                : Alignment.center,
                            child: Semantics(
                              button: true,
                              label: 'Botón: añadir actividad',
                              excludeSemantics: true,
                              child: FilledButton.icon(
                                onPressed: _addActivity,
                                icon: const Icon(Icons.add, size: 28),
                                label: const Text('Añadir'),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Aviso de "hay más actividades abajo". Desaparece al llegar
                // al final de la lista.
                if (_moreBelow)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(32, 40, 32, 12),
                      decoration: BoxDecoration(
                        // Difumina el contenido que queda por debajo.
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [background.withAlpha(0), background],
                        ),
                      ),
                      child: Center(
                        child: Semantics(
                          button: true,
                          label: 'Hay más actividades. Bajar para verlas',
                          excludeSemantics: true,
                          child: FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 64),
                            ),
                            onPressed: _scrollDown,
                            icon: const Icon(
                              Icons.keyboard_arrow_down,
                              size: 32,
                            ),
                            label: const Text('Hay más actividades'),
                          ),
                        ),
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

  // Aviso fijo de error: sale encima de la lista y no se quita solo; se quita
  // con el botón "Entendido". Los lectores de pantalla lo anuncian al salir.
  Widget _buildErrorBanner(bool staffView) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final align = staffView ? TextAlign.start : TextAlign.center;

    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: staffView
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Text(
                _actionError!,
                style: text.titleMedium?.copyWith(
                  color: scheme.onErrorContainer,
                ),
                textAlign: align,
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 64),
                  textStyle: text.titleLarge,
                ),
                onPressed: _dismissError,
                child: const Text('Entendido'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Contenido entre el título y el botón "Añadir": cargando, error,
  // vacío o la lista de tarjetas. El botón "Añadir" sale siempre en la
  // pestaña de actuales, también sin actividades, para poder crear la primera.
  List<Widget> _buildActivityList(bool staffView, bool showCompleted) {
    final theme = Theme.of(context);
    final session = context.watch<Session>();
    final align = staffView ? TextAlign.start : TextAlign.center;
    final showText = staffView ? true : session.showText;
    // En vista de tutor o administradora no se muestran pictogramas.
    final showPictos = staffView ? false : session.showPictograms;

    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    if (_error != null) {
      return [
        Semantics(
          liveRegion: true,
          child: Text(
            _error!,
            style: theme.textTheme.titleMedium,
            textAlign: align,
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: staffView ? Alignment.centerLeft : Alignment.center,
          child: FilledButton(
            onPressed: _load,
            child: const Text('Reintentar'),
          ),
        ),
        const SizedBox(height: 36),
      ];
    }

    // Pestaña "Tareas completadas": solo las hechas, sin botones.
    if (showCompleted) {
      final done = _activities.where((a) => a.done).toList();
      if (done.isEmpty) {
        return [
          Text(
            'Todavía no has completado ninguna tarea.',
            style: theme.textTheme.titleMedium,
            textAlign: align,
          ),
          const SizedBox(height: 36),
        ];
      }
      return [
        for (final activity in done) ...[
          ActivityCard(
            key: activity.id == done.first.id ? _firstCardKey : null,
            activity: activity,
            showText: showText,
            showPictograms: showPictos,
          ),
          const SizedBox(height: 36),
        ],
      ];
    }

    // Sin ninguna actividad.
    if (_activities.isEmpty) {
      return [
        Text(
          'Todavía no hay actividades.',
          style: theme.textTheme.titleMedium,
          textAlign: align,
        ),
        const SizedBox(height: 36),
      ];
    }

    // Lo que se enseña: al alumno, solo las pendientes.
    final activities = _visibleActivities;

    // Hay actividades, pero todas están hechas (solo pasa en la vista del
    // alumno, que oculta las hechas).
    // TODO: confirmar este texto con el grupo (no está en el prototipo).
    if (activities.isEmpty) {
      return [
        Text(
          'No tienes tareas pendientes.',
          style: theme.textTheme.titleMedium,
          textAlign: align,
        ),
        const SizedBox(height: 36),
      ];
    }

    return [
      for (final activity in activities) ...[
        ActivityCard(
          key: activity.id == activities.first.id ? _firstCardKey : null,
          activity: activity,
          showText: showText,
          showPictograms: showPictos,
          onAnnotate: (!staffView && activity.isDiningRoomTask)
              ? () => _openDiningRoom(activity)
              : null,
          onPlanB: (!staffView && activity.planId != null)
              ? () => context.push('/activities/planb/${activity.planId}')
              : null,
          onDone: () => _markDone(activity),
          onEdit: (activity.classId == null && !activity.isCenterTask)
              ? () => _editActivity(activity)
              : null,
          onDelete:
              (activity.classId == null &&
                  (!activity.isCenterTask || staffView))
              ? () => _confirmDelete(activity)
              : null,
        ),
        const SizedBox(height: 36),
      ],
    ];
  }

  // endregion
}

// region Tarjeta de actividad

/// Una actividad: título y descripción (con sus pictogramas), fecha, horas y
/// los botones ✓ y ✗ (más "Anotar" si es tarea de comedor).
/// Los botones son opcionales: si una acción es null, su botón no sale.
/// Así la pestaña de completadas usa la misma tarjeta sin botones.
/// Con pictogramas activados (alumno), si la actividad no trae ninguno propio
/// se dibuja el de "Actividad". La marca de "hecha" y los botones van con icono.
class ActivityCard extends StatelessWidget {
  /// Actividad que se muestra en la tarjeta.
  final Activity activity;
  /// Indica si se muestra el texto de la actividad.
  final bool showText;
  /// Indica si se muestran los pictogramas de la actividad.
  final bool showPictograms;
  /// Acción para anotar una tarea de comedor.
  final VoidCallback? onAnnotate;
  /// Acción para ver el plan B de la actividad.
  final VoidCallback? onPlanB;
  /// Acción para marcar la actividad como completada.
  final VoidCallback? onDone;
  /// Acción para editar la actividad.
  final VoidCallback? onEdit;
  /// Acción para descartar o eliminar la actividad.
  final VoidCallback? onDelete;

  /// Crea una tarjeta de actividad con sus acciones opcionales.
  const ActivityCard({
    super.key,
    required this.activity,
    this.showText = true,
    this.showPictograms = true,
    this.onAnnotate,
    this.onPlanB,
    this.onDone,
    this.onEdit,
    this.onDelete,
  });

  // Medidas de la fila inferior (hora + botones).
  // Separación mínima entre el recuadro de la hora y los botones.
  static const _gap = 12.0;
  // Ancho de los botones de 64 px y los 20 px que hay entre ellos (como
  // mínimo, el de dos botones; con plan B, el de tres).
  double get _actionsWidth {
    final count = onPlanB != null ? 3 : 2;
    return 64.0 * count + 20.0 * (count - 1);
  }

  bool get _hasVisibleTitleText => showText && activity.title.isNotEmpty;
  bool get _hasVisibleTitlePictos =>
      showPictograms && activity.titlePictos.isNotEmpty;
  bool get _hasVisibleDescText => showText && activity.description.isNotEmpty;
  bool get _hasVisibleDescPictos =>
      showPictograms && activity.descriptionPictos.isNotEmpty;

  bool get _hasAnyVisibleContent =>
      _hasVisibleTitleText ||
      _hasVisibleTitlePictos ||
      _hasVisibleDescText ||
      _hasVisibleDescPictos;

  // Nombre para los tooltips y lectores de pantalla.
  String get _name {
    if (_hasVisibleTitleText) return activity.title;
    if (_hasVisibleDescText) return activity.description;
    if (activity.title.isNotEmpty) return activity.title;
    if (_hasVisibleTitlePictos || _hasVisibleDescPictos) {
      return 'actividad con pictogramas';
    }
    return activity.displayTitle;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final pictoFallback = !showText && !_hasAnyVisibleContent;
    final textFallback = !_hasAnyVisibleContent && !pictoFallback;
    // Con pictogramas activados y ninguno propio, se pone el de "Actividad".
    final defaultPicto =
        showPictograms && !_hasVisibleTitlePictos && !pictoFallback;

    final cardColor = activity.isCenterTask
        ? const Color(0xFFFFE082)
        : activity.done
        ? scheme.secondaryContainer.withAlpha(120)
        : scheme.primaryContainer.withAlpha(140);

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (textFallback)
                      _TextBox(text: 'Actividad', style: text.titleLarge),
                    if (pictoFallback)
                      _IconBox(
                        icon: Icons.event_note_rounded,
                        size: 72,
                        color: scheme.primary,
                      ),

                    if (_hasVisibleTitleText)
                      _TextBox(text: activity.title, style: text.titleLarge),
                    if (_hasVisibleTitlePictos) ...[
                      if (_hasVisibleTitleText) const SizedBox(height: 12),
                      _PictoWrap(ids: activity.titlePictos, size: 72),
                    ],
                    if (defaultPicto) ...[
                      if (_hasVisibleTitleText || textFallback)
                        const SizedBox(height: 12),
                      const _DefaultPictoBox(),
                    ],

                    if (_hasVisibleDescText || _hasVisibleDescPictos) ...[
                      const SizedBox(height: 20),
                      Divider(color: scheme.outlineVariant, height: 1),
                      const SizedBox(height: 20),
                      if (_hasVisibleDescText)
                        _TextBox(
                          text: activity.description,
                          style: text.bodyLarge,
                        ),
                      if (_hasVisibleDescPictos) ...[
                        if (_hasVisibleDescText) const SizedBox(height: 12),
                        _PictoWrap(ids: activity.descriptionPictos, size: 48),
                      ],
                    ],

                    // Día de la actividad, porque se muestran todas.
                    const SizedBox(height: 20),
                    Text(activity.dateLabel, style: text.bodyLarge),
                  ],
                ),
              ),
              if (onAnnotate != null) ...[
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: onAnnotate,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF004D5E),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 56),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: PictoLabel(
                    picto: UiPictos.edit,
                    text: 'Anotar',
                    pictoSize: 32,
                    gap: 8,
                    showText: showText,
                    showPictos: showPictograms,
                    style: text.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              // Pincel: abre el formulario para modificar la actividad.
              if (onEdit != null) ...[
                const SizedBox(width: 12),
                IconButton.filledTonal(
                  tooltip: 'Editar "$_name"',
                  iconSize: 28,
                  constraints: const BoxConstraints(
                    minWidth: 56,
                    minHeight: 56,
                  ),
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit),
                ),
              ],
            ],
          ),
          const SizedBox(height: 28),
          // Hora y botones. Si caben, van en la misma línea; si la pantalla
          // es estrecha (o el texto muy grande), los botones bajan debajo de
          // la hora en vez de salirse de la tarjeta.
          LayoutBuilder(
            builder: (context, constraints) {
              final timeStyle = text.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              );

              // Ancho real del recuadro de la hora: el texto (con la escala
              // de texto del usuario) más los 14 px de relleno a cada lado.
              final timeWidth =
                  _textWidth(context, activity.timeRange, timeStyle) + 28;

              final fitsInRow =
                  constraints.maxWidth >= timeWidth + _gap + _actionsWidth;

              final time = _buildTime(scheme, timeStyle);
              final actions = _buildActions(scheme);

              if (fitsInRow) {
                // ✓ y ✗ centrados en el espacio que queda entre la hora y
                // el borde derecho de la tarjeta.
                return Row(
                  children: [
                    time,
                    Expanded(
                      child: Center(
                        // Desplazamiento de 14 px (la mitad del relleno de
                        // 28 px de la tarjeta) para centrar los botones
                        // hasta el borde de la tarjeta y no hasta su relleno.
                        child: Transform.translate(
                          offset: const Offset(14, 0),
                          child: actions,
                        ),
                      ),
                    ),
                  ],
                );
              }

              // Pantalla estrecha: la hora arriba y los botones debajo.
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  time,
                  const SizedBox(height: 20),
                  Center(child: actions),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // Horas en recuadro pastel, sin contorno (como en el boceto).
  Widget _buildTime(ColorScheme scheme, TextStyle? style) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(activity.timeRange, style: style),
    );
  }

  // Los botones: ✓ (o el check de "hecha") y ✗. Van en un Wrap para que, si
  // ni siquiera caben los dos en una línea, el segundo pase a la siguiente.
  // Si la acción es null, su botón no sale.
  Widget _buildActions(ColorScheme scheme) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 20,
      runSpacing: 12,
      children: [
        // Plan B: botón naranja con exclamación.
        if (onPlanB != null)
          IconButton.filled(
            tooltip: 'Ver plan B de "$_name"',
            iconSize: 32,
            constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFFFF9800),
              foregroundColor: Colors.black,
            ),
            onPressed: onPlanB,
            icon: const Icon(Icons.priority_high),
          ),
        if (activity.done)
          Semantics(
            label: 'Actividad hecha',
            child: SizedBox(
              width: 64,
              height: 64,
              child: Icon(Icons.check_circle, size: 40, color: scheme.primary),
            ),
          )
        else if (onDone != null)
          IconButton.filledTonal(
            tooltip: 'Marcar "$_name" como hecha',
            iconSize: 32,
            constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
            onPressed: onDone,
            icon: const Icon(Icons.check),
          ),
        if (onDelete != null)
          IconButton.filledTonal(
            tooltip: 'Eliminar "$_name"',
            iconSize: 32,
            constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
            onPressed: onDelete,
            icon: const Icon(Icons.close),
          ),
      ],
    );
  }

  // Mide lo que ocupa un texto de una línea con la escala de texto que tenga
  // el usuario (la que fija ThemeController en main.dart).
  double _textWidth(BuildContext context, String value, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}

// Rectángulo con un texto dentro. Tiene el mismo aspecto que el de los
// pictogramas (_PictoWrap), pero es otro recuadro, para que se vea que el
// texto y los dibujos son cosas distintas.
class _TextBox extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const _TextBox({required this.text, this.style});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      // Ocupa todo el ancho disponible, igual que el de los pictogramas.
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant, width: 1.5),
      ),
      // Sin límite de líneas: el texto nunca se corta.
      child: Text(text, style: style),
    );
  }
}

// Rectángulo con un icono de respaldo cuando se ocultan los textos y no hay
// pictogramas asociados a la actividad.
class _IconBox extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color color;

  const _IconBox({required this.icon, required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant, width: 1.5),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Icon(icon, size: size, color: color),
        ),
      ),
    );
  }
}

// Rectángulo con los pictogramas de ARASAAC dentro. Si no caben en una
// línea, pasan a la siguiente. Son decorativos para el lector de pantalla
// (ExcludeSemantics): el nombre de la actividad ya lo da el texto o el
// tooltip de los botones.
class _PictoWrap extends StatelessWidget {
  final List<int> ids;
  final double size;

  const _PictoWrap({required this.ids, required this.size});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        // Ocupa todo el ancho disponible, para que se vea como un rectángulo.
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant, width: 1.5),
        ),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final id in ids)
              // Tamaño fijo, para que el indicador de carga no cambie el
              // tamaño del hueco mientras llega la imagen.
              SizedBox(
                width: size,
                height: size,
                child: PictoImage(picto: Picto.fromId(id), size: size),
              ),
          ],
        ),
      ),
    );
  }
}

// Rectángulo con el pictograma de "Actividad", para las actividades que no
// traen ninguno propio. Tiene el mismo aspecto que _PictoWrap, pero dibuja un
// pictograma de la interfaz (UiPictos). Es decorativo para el lector de
// pantalla: el nombre de la actividad ya lo da el texto.
class _DefaultPictoBox extends StatelessWidget {
  const _DefaultPictoBox();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant, width: 1.5),
        ),
        child: const Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 72,
            height: 72,
            child: TaskPictoImage(UiPictos.activity, size: 72),
          ),
        ),
      ),
    );
  }
}

// endregion
