import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../models/activity.dart';
import '../state/session.dart';

class ActivitiesScreen extends StatefulWidget {
  /// Si viene, es la vista de tutor/administradora (alineada a la izquierda).
  final String? studentName;
  const ActivitiesScreen({super.key, this.studentName});

  @override
  State<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends State<ActivitiesScreen> {
  // TODO: cargar de la API cuando exista el endpoint de actividades.
  final List<Activity> _activities = const [
    Activity(
      id: 1,
      title: 'Lavarse los dientes',
      description: 'Después del desayuno',
      time: '08:30',
    ),
    Activity(
      id: 2,
      title: 'Ir al colegio',
      description: 'Coger la mochila',
      time: '09:00',
    ),
    Activity(
      id: 3,
      title: 'Hacer los deberes',
      description: 'Matemáticas y lengua',
      time: '17:00',
    ),
  ].toList();

  final _scroll = ScrollController();

  // Sirve para medir lo que ocupa una tarjeta.
  final _firstCardKey = GlobalKey();

  /// ¿Queda contenido por ver más abajo? Controla el aviso de "más actividades".
  bool _moreBelow = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateMoreBelow);
    // Comprueba el estado inicial, cuando ya se ha dibujado la pantalla.
    _updateMoreBelow();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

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

  void _markDone(Activity activity) {
    setState(() {
      final i = _activities.indexWhere((a) => a.id == activity.id);
      _activities[i] = activity.copyWith(done: true);
    });
    // TODO: avisar a la API.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '¡Bien hecho!',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      );
  }

  Future<void> _confirmDelete(Activity activity) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Seguro que quieres eliminar esta actividad?'),
        content: Text(activity.title),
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

    if (ok == true && mounted) {
      setState(() => _activities.removeWhere((a) => a.id == activity.id));
      // TODO: borrar en la API.
    }
  }

  void _addActivity() {
    // TODO: pantalla de alta de actividad.
  }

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
          onPressed: () => context.go('/admin'),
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
                        for (final activity in _activities) ...[
                          ActivityCard(
                            key: activity.id == _activities.first.id
                                ? _firstCardKey
                                : null,
                            activity: activity,
                            onDone: () => _markDone(activity),
                            onDelete: () => _confirmDelete(activity),
                          ),
                          const SizedBox(height: 36),
                        ],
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
}

class ActivityCard extends StatelessWidget {
  final Activity activity;
  final VoidCallback onDone;
  final VoidCallback onDelete;

  const ActivityCard({
    super.key,
    required this.activity,
    required this.onDone,
    required this.onDelete,
  });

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
                label: 'Pictograma de ${activity.title}',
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
                    Text(activity.title, style: text.titleLarge),
                    const SizedBox(height: 8),
                    // Sin límite de líneas: el texto nunca se corta.
                    Text(
                      activity.description,
                      style: text.bodyLarge,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              // Hora en recuadro pastel, sin contorno (como en el boceto).
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  activity.time,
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
                            tooltip: 'Marcar "${activity.title}" como hecha',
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
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}