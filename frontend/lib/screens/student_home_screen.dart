import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/activity.dart';
import '../state/session.dart';
import '../widgets/mascot.dart';
import '../widgets/task_pictos.dart';
import '../widgets/ui_pictos.dart';

// Pantalla de inicio del alumno: lo primero que ve al entrar en la app.
// Enseña sus próximas actividades y, si es "Capaz" (independencia), el botón
// "Añadir actividad", que abre la agenda directamente en el modo Añadir
// (/agenda?mode=add), donde se elige el hueco y se rellena el formulario
// sencillo. La navegación al resto de vistas va en la barra inferior.
class StudentHomeScreen extends StatefulWidget {
  const StudentHomeScreen({super.key});

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  // region Estado

  // Cuántas actividades próximas se enseñan (como máximo, 2).
  static const _shown = 2;

  // Ancho máximo del contenido centrado (para calcular el hueco de la esquina).
  static const _contentMaxWidth = 720.0;

  // Próximas actividades del alumno, ordenadas por inicio.
  List<Activity> _upcoming = [];

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _error;

  // Alumno que ha entrado.
  String? get _studentId => context.read<Session>().user?.id;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    _load();
  }

  // endregion

  // region Carga de datos

  // Pide las actividades a GET /alum/{id}/act y se queda con las próximas:
  // las que no están hechas y todavía no han terminado (si una ya ha empezado
  // pero sigue en curso, también cuenta), ordenadas por hora de inicio.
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
      // Activity sabe compararse: día de inicio primero y luego la hora.
      final upcoming = data
          .map(Activity.fromJson)
          .where((a) => !a.done && _endOf(a).isAfter(now))
          .toList()
        ..sort();
      // Solo se enseñan las 2 primeras.
      setState(() => _upcoming = upcoming.take(_shown).toList());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) context.read<Session>().logout();
    } catch (_) {
      // Datos que no tienen el formato esperado (por ejemplo, una fecha rara).
      if (!mounted) return;
      setState(() => _error = 'No he podido leer las actividades.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Momento en el que termina una actividad (día de fin y hora de fin).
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

  // Cuándo empieza, para el texto de arriba de cada actividad: solo la hora
  // si es hoy, "Mañana 08:30" si es mañana, y el día y la hora si es otro día.
  String _whenLabel(Activity a) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    if (a.startDate == today) return a.start;
    if (a.startDate == tomorrow) return 'Mañana ${a.start}';
    return '${ApiClient.formatDate(a.startDate)} ${a.start}';
  }

  // endregion

  // region Acciones

  // Abre la agenda directamente en el modo Añadir (HU-25): el alumno elige un
  // hueco libre y rellena el formulario sencillo (título y un pictograma).
  // OJO: la API solo deja crear al alumno si tiene la independencia en
  // "Capaz"; por eso el botón solo sale en ese caso.
  void _createTask() => context.go('/agenda?mode=add');

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, screen) {
            // Hueco libre a cada lado del contenido centrado.
            final sideSpace = (screen.maxWidth - _contentMaxWidth) / 2;
            // Si hay sitio, la mascota va en la esquina de la ventana.
            final roomy = sideSpace >= 120;
            final cornerSize = (sideSpace - 8).clamp(120.0, 180.0).toDouble();

            return Stack(
              children: [
                // Menú de alumno: centrado y SIN scroll. Título arriba,
                // botones abajo y las actividades ocupan el espacio que queda
                // en medio.
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints:
                    const BoxConstraints(maxWidth: _contentMaxWidth),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
                      child: Column(
                        children: [
                          // Pantalla estrecha: la mascota ocupa su fila.
                          if (!roomy) ...[
                            const Align(
                              alignment: Alignment.centerRight,
                              child: Mascot(size: 120),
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
                          // Globo FIJO: siempre está, haya o no actividades, y
                          // ocupa todo el hueco entre el título y los botones.
                          // Dentro va lo que toque: ruedecita, error, aviso de
                          // vacío o las próximas actividades. Si no caben,
                          // FittedBox las reduce lo justo en vez de hacer
                          // scroll.
                          Expanded(child: _buildBubble()),
                          // Añadir actividad solo se ofrece a los alumnos
                          // "Capaces".
                          if (session.isCapable) ...[
                            const SizedBox(height: 24),
                            _buildAddButton(),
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
    );
  }

  // Globo de bordes redondeados donde viven las actividades. Mismo estilo que
  // las tarjetas de la pantalla de actividades: color pastel, sin contorno y
  // con el mismo relleno. No desaparece nunca.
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

  // Lo que va dentro del globo: cargando, error, vacío o las actividades.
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

    // Con pictogramas activados, los avisos llevan un dibujo encima.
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

    // Las próximas actividades (como mucho 2), una debajo de otra.
    return [
      for (var i = 0; i < _upcoming.length; i++) ...[
        if (i > 0) const SizedBox(height: 32),
        _UpcomingItem(
          activity: _upcoming[i],
          when: _whenLabel(_upcoming[i]),
        ),
      ],
    ];
  }

  // Botón grande con pictograma de ARASAAC y/o texto (según el alumno).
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

// endregion
}

// region Actividad próxima

// Una actividad de la lista: la hora en un recuadro pastel y debajo UN solo
// recuadro con los pictogramas y/o el título según la configuración del
// alumno.
class _UpcomingItem extends StatelessWidget {
  final Activity activity;

  // Texto de la hora: "08:30", "Mañana 08:30"...
  final String when;

  const _UpcomingItem({required this.activity, required this.when});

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

    // Los lectores de pantalla leen la hora y el título juntos.
    return Semantics(
      container: true,
      label: '$when. $spokenLabel',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hora de inicio, en recuadro pastel (como en las tarjetas).
            Container(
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
            const SizedBox(height: 12),

            // Un único recuadro para pictogramas y/o título.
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
                    Flexible(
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
                    )
                  else if (needsDefaultPicto)
                    const TaskPictoImage(UiPictos.activity, size: 72),

                  if ((hasPicto || needsDefaultPicto) && hasText)
                    const SizedBox(width: 16),

                  if (hasText)
                    Expanded(
                      flex: (hasPicto || needsDefaultPicto) ? 2 : 1,
                      child: Text(
                        activity.title,
                        textAlign: TextAlign.center,
                        style: text.titleLarge,
                      ),
                    ),

                  if (needsTextFallback)
                    Expanded(
                      child: Text(
                        'Actividad',
                        textAlign: TextAlign.center,
                        style: text.titleLarge,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// endregion