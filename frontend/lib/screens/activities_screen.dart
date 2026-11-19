import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/activity.dart';
import '../state/session.dart';
import 'activity_form_screen.dart';

// Actividades de un alumno. La ve el propio alumno (sin parámetros) o un
// tutor/administradora (con el id y el nombre del alumno).
class ActivitiesScreen extends StatefulWidget {
  /// Alumno del que se muestran las actividades. Si no viene, se usa el
  /// usuario que ha iniciado sesión (vista del alumno).
  final String? studentId;

  /// Si viene, es la vista de tutor/administradora (alineada a la izquierda).
  final String? studentName;

  const ActivitiesScreen({super.key, this.studentId, this.studentName});

  @override
  State<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends State<ActivitiesScreen> {
  // region Estado

  // Actividades cargadas de la API, ordenadas por fecha y hora.
  List<Activity> _activities = [];

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _error;

  final _scroll = ScrollController();

  // Sirve para medir lo que ocupa una tarjeta.
  final _firstCardKey = GlobalKey();

  /// ¿Queda contenido por ver más abajo? Controla el aviso de "más actividades".
  bool _moreBelow = false;

  // Alumno del que se piden las actividades: el de la ruta o, si no hay,
  // el usuario que ha entrado.
  String? get _studentId =>
      widget.studentId ?? context.read<Session>().user?.id;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateMoreBelow);
    _load();
    // Comprueba el estado inicial, cuando ya se ha dibujado la pantalla.
    _updateMoreBelow();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // endregion

  // region Carga de datos

  // Pide las actividades a GET /alum/{id}/act y las ordena por fecha y hora.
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

    try {
      final api = context.read<Session>().api;
      final data = await api.getActivities(id);
      if (!mounted) return;
      // Activity sabe compararse: fecha primero y luego hora de inicio.
      setState(() => _activities = data.map(Activity.fromJson).toList()..sort());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) context.read<Session>().logout();
    } catch (e) {
      // Datos que no tienen el formato esperado (por ejemplo, una fecha rara).
      debugPrint('Actividades con formato inesperado: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido leer las actividades.');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        // Al cambiar el contenido hay que volver a mirar si hay más abajo.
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

  // Marca la actividad como hecha. Solo en la app: la API no tiene dónde
  // guardarlo, así que al recargar la pantalla se pierde.
  void _markDone(Activity activity) {
    setState(() {
      final i = _activities.indexWhere((a) => a.id == activity.id);
      _activities[i] = activity.copyWith(done: true);
    });
    // TODO: avisar a la API cuando exista un endpoint para "hecha".
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF004D5E), // azul petróleo oscuro
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          duration: const Duration(seconds: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFFFD54F), width: 2),
          ),
          content: Semantics(
            liveRegion: true, // los lectores de pantalla lo anuncian solos
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFFFFD54F), // amarillo suave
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
    final ok = await showDialog<bool>(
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

    if (ok != true || !mounted) return;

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
            backgroundColor: const Color(0xFFEF5350), // rojo claro
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            duration: const Duration(seconds: 4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Colors.black, width: 2),
            ),
            content: Semantics(
              liveRegion: true, // los lectores de pantalla lo anuncian solos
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
      if (!mounted) return;
      // La actividad se queda en la lista y se avisa del motivo.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Semantics(liveRegion: true, child: Text(e.message)),
          ),
        );
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    }
  }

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

    return Scaffold(
      appBar: AppBar(
        leading: staffView
            ? IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back),
          // El tutor vuelve a su inicio; la administradora, al listado.
          onPressed: () => context.go(session.isTutor ? '/tutor' : '/admin'),
        )
            : null,
        actions: [
          if (!staffView)
            TextButton(onPressed: session.logout, child: const Text('Salir')),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: staffView ? Alignment.topLeft : Alignment.topCenter,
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
                                : '${session.displayName}, estas son tus actividades:',
                            style: text.headlineMedium,
                            textAlign:
                            staffView ? TextAlign.start : TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 56),
                        // Cargando, error, vacío o las tarjetas.
                        ..._buildActivityList(staffView),
                        const SizedBox(height: 16),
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

  // Contenido entre el título y el botón "Añadir": cargando, error,
  // vacío o la lista de tarjetas. El botón "Añadir" sale siempre, también
  // sin actividades, para poder crear la primera.
  List<Widget> _buildActivityList(bool staffView) {
    final theme = Theme.of(context);
    final align = staffView ? TextAlign.start : TextAlign.center;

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
          child: Text(_error!, style: theme.textTheme.titleMedium, textAlign: align),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: staffView ? Alignment.centerLeft : Alignment.center,
          child: FilledButton(onPressed: _load, child: const Text('Reintentar')),
        ),
        const SizedBox(height: 36),
      ];
    }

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

    return [
      for (final activity in _activities) ...[
        ActivityCard(
          key: activity.id == _activities.first.id ? _firstCardKey : null,
          activity: activity,
          onDone: () => _markDone(activity),
          onEdit: () => _editActivity(activity),
          onDelete: () => _confirmDelete(activity),
        ),
        const SizedBox(height: 36),
      ],
    ];
  }

// endregion
}

// region Tarjeta de actividad

// Una actividad: pictograma, texto, fecha, horas y los botones ✓ y ✗.
class ActivityCard extends StatelessWidget {
  final Activity activity;
  final VoidCallback onDone;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const ActivityCard({
    super.key,
    required this.activity,
    required this.onDone,
    required this.onEdit,
    required this.onDelete,
  });

  // Medidas de la fila inferior (hora + botones).
  // Separación mínima entre el recuadro de la hora y los botones.
  static const _gap = 12.0;
  // Ancho de los dos botones de 64 px y los 20 px que hay entre ellos.
  static const _actionsWidth = 64 + 20 + 64.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: activity.done
            ? scheme.secondaryContainer.withAlpha(120)
            : scheme.primaryContainer.withAlpha(140),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // TODO: sustituir por el pictograma real.
              Semantics(
                label: 'Pictograma de ${activity.displayTitle}',
                child: Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: scheme.surface.withAlpha(200),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(Icons.image, size: 44, color: scheme.primary),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Sin límite de líneas: el texto nunca se corta.
                    Text(activity.displayTitle, style: text.titleLarge),
                    const SizedBox(height: 8),
                    // Día de la actividad, porque se muestran todas.
                    Text(activity.dateLabel, style: text.bodyLarge),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Pincel: abre el formulario para modificar la actividad.
              IconButton.filledTonal(
                tooltip: 'Editar "${activity.displayTitle}"',
                iconSize: 28,
                constraints: const BoxConstraints(
                  minWidth: 56,
                  minHeight: 56,
                ),
                onPressed: onEdit,
                icon: const Icon(Icons.edit),
              ),
            ],
          ),
          const SizedBox(height: 28),
<<<<<<< Updated upstream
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
=======
          Row(
            children: [
              // Horas en recuadro pastel, sin contorno (como en el boceto).
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  activity.timeRange,
                  style: text.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              // ✓ y ✗ centrados en el espacio que queda entre la hora y
              // el borde derecho de la tarjeta.
              Expanded(
                child: Center(
                  // Desplazamiento de 14 px (la mitad del relleno de 28 px
                  // de la tarjeta) para centrar los botones hasta el borde
                  // de la tarjeta y no hasta su relleno.
                  child: Transform.translate(
                    offset: const Offset(14, 0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (activity.done)
                          Semantics(
                            label: 'Actividad hecha',
                            child: SizedBox(
                              width: 64,
                              height: 64,
                              child: Icon(
                                Icons.check_circle,
                                size: 40,
                                color: scheme.primary,
                              ),
                            ),
                          )
                        else
                          IconButton.filledTonal(
                            tooltip:
                            'Marcar "${activity.displayTitle}" como hecha',
                            iconSize: 32,
                            constraints: const BoxConstraints(
                              minWidth: 64,
                              minHeight: 64,
                            ),
                            onPressed: onDone,
                            icon: const Icon(Icons.check),
                          ),
                        const SizedBox(width: 20),
                        IconButton.filledTonal(
                          tooltip: 'Eliminar "${activity.displayTitle}"',
                          iconSize: 32,
                          constraints: const BoxConstraints(
                            minWidth: 64,
                            minHeight: 64,
                          ),
                          onPressed: onDelete,
                          icon: const Icon(Icons.close),
>>>>>>> Stashed changes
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
  Widget _buildActions(ColorScheme scheme) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 20,
      runSpacing: 12,
      children: [
        if (activity.done)
          Semantics(
            label: 'Actividad hecha',
            child: SizedBox(
              width: 64,
              height: 64,
              child: Icon(
                Icons.check_circle,
                size: 40,
                color: scheme.primary,
              ),
            ),
          )
        else
          IconButton.filledTonal(
            tooltip: 'Marcar "${activity.title}" como hecha',
            iconSize: 32,
            constraints: const BoxConstraints(
              minWidth: 64,
              minHeight: 64,
            ),
            onPressed: onDone,
            icon: const Icon(Icons.check),
          ),
        IconButton.filledTonal(
          tooltip: 'Eliminar "${activity.title}"',
          iconSize: 32,
          constraints: const BoxConstraints(
            minWidth: 64,
            minHeight: 64,
          ),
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

// endregion