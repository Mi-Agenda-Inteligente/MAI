import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/activity.dart';
import '../state/session.dart';
import '../widgets/mascot.dart';
import '../widgets/task_pictos.dart';
import '../widgets/ui_pictos.dart';
import 'dining_room_classes_screen.dart';
import 'menu_delivery_classes_screen.dart';

class StudentHomeScreen extends StatefulWidget {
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

    try {
      final api = context.read<Session>().api;
      final data = await api.getActivities(id);
      if (!mounted) return;
      final now = DateTime.now();
      final upcoming = data
          .map(Activity.fromJson)
          .where((a) => !a.done && _endOf(a).isAfter(now))
          .toList()
        ..sort();
      setState(() => _upcoming = upcoming.take(_shown).toList());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) context.read<Session>().logout();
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
        builder: (_) => DiningRoomClassesScreen(
          studentId: id,
          activity: activity,
        ),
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
        builder: (_) => MenuDeliveryClassesScreen(
          studentId: id,
          activity: activity,
        ),
      ),
    );

    if (completed == true && mounted) {
      await _load();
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

            return Stack(
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints:
                    const BoxConstraints(maxWidth: _contentMaxWidth),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
                      child: Column(
                        children: [
                          if (!roomy) ...[
                            const Align(
                              alignment: Alignment.centerRight,
                              child: Pet(size: 120),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Semantics(
                            header: true,
                            child: PictoLabel(
                              picto: UiPictos.activity,
                              text: 'Estas son tus próximas actividades:',
                              style: text.headlineMedium,
                              textAlign: TextAlign.center,
                              pictoSize: 56,
                              direction: Axis.vertical,
                              gap: 8,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Expanded(child: _buildBubble()),
                          if (session.isCapable) ...[
                            const SizedBox(height: 24),
                            _buildAddButton(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (roomy)
                  Positioned(
                    top: 8,
                    right: 16,
                    child: Pet(size: cornerSize),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBubble() {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withAlpha(140),
        borderRadius: BorderRadius.circular(32),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: constraints.maxWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _buildBubbleContent(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildBubbleContent() {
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
            child: const PictoLabel(
              picto: UiPictos.retry,
              text: 'Reintentar',
            ),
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
      for (var i = 0; i < _upcoming.length; i++) ...[
        if (i > 0) const SizedBox(height: 32),
        _UpcomingItem(
          activity: _upcoming[i],
          when: _whenLabel(_upcoming[i]),
          onAnnotate: _upcoming[i].isDiningRoomTask
              ? () => _openDiningRoom(_upcoming[i])
              : (_upcoming[i].isCenterTask &&
              (_upcoming[i]
                  .title
                  .toLowerCase()
                  .contains('repartir menú') ||
                  _upcoming[i]
                      .title
                      .toLowerCase()
                      .contains('repartir menu')))
              ? () => _openMenuDelivery(_upcoming[i])
              : null,
        ),
      ],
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

  const _UpcomingItem({
    required this.activity,
    required this.when,
    this.onAnnotate,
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

    final spokenLabel = activity.title.isNotEmpty ? activity.title : 'Actividad';

    return Semantics(
      container: true,
      label: '$when. $spokenLabel',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
                      style:
                      text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: activity.isCenterTask
                  ? const Color(0xFFFFE082)
                  : scheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: activity.isCenterTask
                    ? const Color(0xFFFFB300)
                    : scheme.outlineVariant,
                width: 1.5,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (hasPicto)
                  ExcludeSemantics(
                    child: Flexible(
                      flex: hasText ? 1 : 0,
                      child: Wrap(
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
                    ),
                  )
                else if (needsDefaultPicto)
                  const ExcludeSemantics(
                    child: TaskPictoImage(UiPictos.activity, size: 72),
                  ),

                if ((hasPicto || needsDefaultPicto) && hasText)
                  const SizedBox(width: 16),

                if (hasText)
                  Expanded(
                    flex: (hasPicto || needsDefaultPicto) ? 2 : 1,
                    child: ExcludeSemantics(
                      child: Text(
                        activity.title,
                        textAlign: TextAlign.center,
                        style: text.titleLarge,
                      ),
                    ),
                  ),

                if (needsTextFallback)
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        'Actividad',
                        textAlign: TextAlign.center,
                        style: text.titleLarge,
                      ),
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
                      showPictos: showPictos,
                      style: text.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
