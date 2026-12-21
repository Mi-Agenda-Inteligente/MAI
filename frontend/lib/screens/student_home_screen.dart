import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../models/activity.dart';
import '../state/session.dart';
import '../widgets/complete_activity_dialogs.dart';
import '../widgets/faded_text.dart';
import '../widgets/mascot.dart';
import '../widgets/task_pictos.dart';
import '../widgets/ui_pictos.dart';
import 'dining_room_classes_screen.dart';
import 'menu_delivery_classes_screen.dart';

/// Pantalla de inicio del alumno con sus próximas actividades y recordatorios.
class StudentHomeScreen extends StatefulWidget {
  /// Crea la pantalla de inicio del alumno.
  const StudentHomeScreen({super.key});

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  static const _shown = 2;
  static const _contentMaxWidth = 720.0;

  List<Activity> _upcoming = [];
  bool _loading = true;
  String? _error;

  String? get _studentId => context.read<Session>().user?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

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
        final userData = await api.getUser(id);
        final rawClasses = userData['classes'] ?? userData['clases'];
        final classNames = rawClasses is List
            ? rawClasses.map((e) => e.toString().trim()).toSet()
            : <String>{};

        if (classNames.isNotEmpty) {
          try {
            final allClasses = await api.getClasses();
            for (final c in allClasses) {
              final cid = (c['id'] as num?)?.toInt();
              final cname = c['nombre']?.toString().trim();
              if (cid != null && cname != null && classNames.contains(cname)) {
                classIds.add(cid);
              }
            }
          } on ApiException catch (e) {
            // Si GET /class da 403 al alumno, probamos GET /class/{cid}/act.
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
                    final act = Activity.fromJson(item as Map<String, dynamic>)
                        .copyWith(classId: cid);
                    byId.putIfAbsent(act.id, () => act);
                  }
                } catch (_) {
                  // Clase inexistente o sin permiso: seguimos probando.
                }
              }
              classIds.clear();
            }
          }
        }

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
      final now = DateTime.now();
      final upcoming =
          byId.values.where((a) => !a.done && _endOf(a).isAfter(now)).toList()
            ..sort();
      setState(() => _upcoming = upcoming.take(_shown).toList());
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

  DateTime _endOf(Activity a) {
    final parts = a.end.split(':');
    final hour = int.tryParse(parts[0]) ?? 0;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return DateTime(
      a.endDate.year,
      a.endDate.month,
      a.endDate.day,
      hour,
      minute,
    );
  }

  String _whenLabel(Activity a) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    if (a.startDate == today) return a.start;
    if (a.startDate == tomorrow) return 'Mañana ${a.start}';
    return '${ApiClient.formatDate(a.startDate)} ${a.start}';
  }

  void _createTask() => context.go('/agenda?mode=add');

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

  Future<void> _openMenuDelivery(Activity activity) async {
    final id = _studentId;
    if (id == null) return;

    final completed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            MenuDeliveryClassesScreen(studentId: id, activity: activity),
      ),
    );

    if (completed == true && mounted) {
      await _load();
    }
  }

  // HU-23: pregunta, marca la actividad como hecha en la API, felicita y
  // recarga la lista.
  Future<void> _markDone(Activity activity) async {
    final confirmed = await askStudentToComplete(context);
    if (!confirmed || !mounted) return;
    final id = _studentId;
    if (id == null) return;
    final session = context.read<Session>();
    final messenger = ScaffoldMessenger.of(context);

    try {
      final data = await session.api.setActivityCompletion(
        id,
        activity.id,
        done: true,
      );
      if (!mounted) return;
      if (data['completa'] == true) {
        // Si no se puede leer la opción de confeti, sale sin confeti.
        var confetti = false;
        try {
          final user = await session.api.getUser(id);
          confetti = personalizationFromApi(user)[confettiKey] ?? false;
        } catch (e) {
          debugPrint('No he podido leer la opción de confeti: $e');
        }
        if (!mounted) return;
        await showCelebration(context, confetti: confetti);
      }
      if (mounted) await _load();
    } on ApiException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
      if (e.isUnauthorized) session.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, screen) {
            final sideSpace = (screen.maxWidth - _contentMaxWidth) / 2;
            final roomy = sideSpace >= 120;
            final cornerSize = (sideSpace - 8).clamp(120.0, 180.0).toDouble();
            // Con poca altura, la cabecera se encoge para dejar sitio.
            final short = screen.maxHeight < 800;

            return Stack(
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: _contentMaxWidth,
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        32,
                        short ? 8 : 16,
                        32,
                        short ? 12 : 32,
                      ),
                      child: Column(
                        children: [
                          if (!roomy) ...[
                            Align(
                              alignment: Alignment.centerRight,
                              child: Pet(size: short ? 72 : 120),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Semantics(
                            header: true,
                            child: PictoLabel(
                              picto: UiPictos.activity,
                              text: 'Estas son tus próximas actividades:',
                              style: short ? text.titleLarge : text.headlineMedium,
                              textAlign: TextAlign.center,
                              pictoSize: short ? 36 : 56,
                              direction: Axis.vertical,
                              gap: 8,
                            ),
                          ),
                          SizedBox(height: short ? 8 : 24),
                          Expanded(child: _buildBubble()),
                          if (session.isCapable) ...[
                            SizedBox(height: short ? 8 : 24),
                            _buildAddButton(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (roomy)
                  Positioned(top: 8, right: 16, child: Pet(size: cornerSize)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBubble() {
    final scheme = Theme.of(context).colorScheme;

    // Sin scroll (accesibilidad). Siempre salen las dos actividades: con
    // poca altura se usan tarjetas compactas y, solo si aún no caben, se
    // reducen.
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 420;
        final dense = constraints.maxHeight < (narrow ? 600 : 430);
        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            // Cuadro que engloba las tareas, con el color pálido de la paleta.
            child: Container(
              width: constraints.maxWidth,
              // Ocupa todo el alto libre y reparte en él las tareas.
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(32),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _buildBubbleContent(dense),
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildBubbleContent(bool dense) {
    final theme = Theme.of(context);

    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    final showPictos = context.read<Session>().showPictograms;

    if (_error != null) {
      return [
        if (showPictos) ...[
          const Center(child: TaskPictoImage(UiPictos.problem, size: 72)),
          const SizedBox(height: 12),
        ],
        Semantics(
          liveRegion: true,
          child: Text(
            _error!,
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: FilledButton(
            onPressed: _load,
            child: const PictoLabel(picto: UiPictos.retry, text: 'Reintentar'),
          ),
        ),
      ];
    }

    if (_upcoming.isEmpty) {
      return [
        if (showPictos) ...[
          const Center(child: TaskPictoImage(UiPictos.nothing, size: 72)),
          const SizedBox(height: 12),
        ],
        Text(
          'No tienes actividades próximas.',
          style: theme.textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
      ];
    }

    return [
      for (var i = 0; i < _upcoming.length; i++)
        Padding(
          padding: EdgeInsets.only(top: i > 0 ? (dense ? 20 : 24) : 0),
          child: _UpcomingItem(
          dense: dense,
          activity: _upcoming[i],
          when: _whenLabel(_upcoming[i]),
          // Las tareas de clase no tienen endpoint para completarse.
          onDone: _upcoming[i].isClassTask
              ? null
              : () => _markDone(_upcoming[i]),
          // Plan B (botón naranja): solo si la actividad tiene uno.
          onPlanB: _upcoming[i].planId != null
              ? () => context.push('/activities/planb/${_upcoming[i].planId}')
              : null,
          onAnnotate: _upcoming[i].isDiningRoomTask
              ? () => _openDiningRoom(_upcoming[i])
              : (_upcoming[i].isCenterTask &&
                    (_upcoming[i].title.toLowerCase().contains(
                          'repartir menú',
                        ) ||
                        _upcoming[i].title.toLowerCase().contains(
                          'repartir menu',
                        )))
              ? () => _openMenuDelivery(_upcoming[i])
              : null,
        ),
        ),
    ];
  }

  Widget _buildAddButton() {
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(64),
        textStyle: Theme.of(context).textTheme.titleLarge,
      ),
      onPressed: _createTask,
      child: const PictoLabel(
        picto: UiPictos.add,
        text: 'Añadir actividad',
        pictoSize: 36,
        gap: 12,
      ),
    );
  }
}

class _UpcomingItem extends StatelessWidget {
  final Activity activity;
  final String when;
  final VoidCallback? onAnnotate;
  final VoidCallback? onPlanB;
  final VoidCallback? onDone;

  /// Tarjeta baja, con la hora dentro, para cuando falta altura.
  final bool dense;

  const _UpcomingItem({
    required this.activity,
    required this.when,
    this.onAnnotate,
    this.onPlanB,
    this.onDone,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final session = context.watch<Session>();

    final showText = session.showText;
    final showPictos = session.showPictograms;

    final hasText = showText && activity.title.isNotEmpty;
    final hasPicto = showPictos && activity.titlePictos.isNotEmpty;
    final needsDefaultPicto = showPictos && !hasPicto;
    final needsTextFallback = !hasText && !hasPicto && !needsDefaultPicto;

    final isClassTask = activity.isClassTask;
    final isCenterTask = activity.isCenterTask;
    final spokenLabel = activity.title.isNotEmpty
        ? activity.title
        : 'Actividad';
    final spokenClass = isClassTask
        ? '. Tarea de clase'
        : (isCenterTask ? '. Tarea del centro' : '');

    final Widget timeChip = ExcludeSemantics(
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 14,
                vertical: 10),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showPictos)
                    const TaskPictoImage(UiPictos.clock, size: 28),
                  if (showPictos && showText) const SizedBox(width: 8),
                  if (showText || !showPictos)
                    Text(
                      when,
                      style: text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          );

    return Semantics(
      container: true,
      label: '$when. $spokenLabel$spokenClass',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!dense) ...[
            timeChip,
            const SizedBox(height: 12),
          ],
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              16,
              dense ? 18 : 24,
              28,
              dense ? 18 : 24,
            ),
            decoration: BoxDecoration(
              color: isCenterTask ? const Color(0xFFFFE082) : scheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isCenterTask
                    ? const Color(0xFFFFB300)
                    : scheme.outlineVariant,
                width: 1.5,
              ),
            ),
            // En móvil no cabe todo en una fila (pictogramas + título +
            // botones): el título se quedaba sin ancho y se veía como una
            // línea vertical. Con poco ancho se apila: pictogramas, título
            // y botones, cada uno en su línea.
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Solo se apila en anchos de móvil: en fila ocupa mucho menos.
                final compact = constraints.maxWidth < 360;
                final hasLead = hasPicto || needsDefaultPicto;
                final hasTitleArea =
                    hasText || needsTextFallback || isClassTask;

                // Pictogramas del título (o el de "Actividad").
                final Widget? lead = hasPicto
                    ? ExcludeSemantics(
                  child: Wrap(
                    alignment: compact
                        ? WrapAlignment.center
                        : WrapAlignment.start,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final id in activity.titlePictos)
                        SizedBox(
                          width: 72,
                          height: 72,
                          child: Image.network(
                            TaskPicto.urlFor(id),
                            width: 72,
                            height: 72,
                            fit: BoxFit.contain,
                          ),
                        ),
                    ],
                  ),
                )
                    : (needsDefaultPicto
                    ? const ExcludeSemantics(
                  child: TaskPictoImage(UiPictos.activity, size: 72),
                )
                    : null);

                // Título y, si es de clase, la etiqueta "Tarea de clase".
                final Widget? titleArea = hasTitleArea
                    ? ExcludeSemantics(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (hasText || needsTextFallback)
                        // Si el título es muy largo, solo se ven las primeras
                        // líneas y el resto se desvanece (con "...").
                        FadedText(
                          hasText ? activity.title : 'Actividad',
                          textAlign: TextAlign.center,
                          style: text.headlineSmall,
                          maxLines: dense ? 2 : 3,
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
                )
                    : null;

                // Botones: Terminar, Anotar y plan B.
                final actions = <Widget>[
                  // Terminar: botón redondo con el tick blanco, sin texto.
                  if (onDone != null)
                    IconButton.filled(
                      tooltip: 'Terminar',
                      onPressed: onDone,
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(54),
                        padding: EdgeInsets.zero,
                        backgroundColor: completedGreen,
                        shape: const CircleBorder(),
                      ),
                      icon: Image.asset(
                        'assets/pictos/tick.png',
                        width: 30,
                        height: 30,
                      ),
                    ),
                  if (onAnnotate != null)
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
                        showPictos: showPictos,
                        style: text.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  // Plan B: botón naranja con exclamación.
                  if (onPlanB != null)
                    IconButton.filled(
                      tooltip: 'Ver plan B',
                      iconSize: 30,
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(54),
                        padding: EdgeInsets.zero,
                        backgroundColor: const Color(0xFFFF9800),
                        foregroundColor: Colors.black,
                      ),
                      onPressed: onPlanB,
                      icon: const Icon(Icons.priority_high),
                    ),
                ];

                if (dense) {
                  final small = lead == null
                      ? null
                      : SizedBox(
                          width: 72,
                          height: 60,
                          child: FittedBox(child: lead),
                        );
                  final buttons = Wrap(spacing: 8, runSpacing: 12, children: actions);

                  // Ancho suficiente: todo en una sola línea.
                  if (constraints.maxWidth >= 360) {
                    return Row(
                      children: [
                        timeChip,
                        const SizedBox(width: 8),
                        if (small != null) small,
                        const SizedBox(width: 8),
                        Expanded(child: titleArea ?? const SizedBox()),
                        const SizedBox(width: 8),
                        buttons,
                      ],
                    );
                  }
                  // Móvil: hora y pictograma a la izquierda; título y
                  // botones a la derecha.
                  return Row(
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [timeChip, if (small != null) small],
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (titleArea != null) titleArea,
                            buttons,
                          ],
                        ),
                      ),
                    ],
                  );
                }

                if (compact) {
                  // Móvil: todo apilado, cada parte con todo el ancho.
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (lead != null) lead,
                      if (lead != null && titleArea != null)
                        const SizedBox(height: 12),
                      if (titleArea != null) titleArea,
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 12,
                          runSpacing: 12,
                          children: actions,
                        ),
                      ],
                    ],
                  );
                }

                // Pantalla ancha: todo en una fila. El Flexible va
                // directamente dentro del Row (si lo envuelve otro widget,
                // deja de funcionar y los pictogramas se comen el ancho).
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (lead != null) Flexible(flex: 1, child: lead),
                    if (hasLead && titleArea != null) const SizedBox(width: 16),
                    if (titleArea != null)
                      Expanded(flex: hasLead ? 2 : 1, child: titleArea),
                    for (final action in actions) ...[
                      const SizedBox(width: 12),
                      action,
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}