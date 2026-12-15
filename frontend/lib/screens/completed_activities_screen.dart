import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/activity.dart';
import '../state/session.dart';
import '../widgets/ui_pictos.dart';
import 'activities_screen.dart';

// PROVISIONAL: lista de tareas completadas del alumno (HU-23, CA-02).
// No hay prototipo de esta pantalla (T-03 y T-04): se ha hecho con las mismas
// tarjetas de la lista de actividades, sin botones, y con textos propios.
// TODO: sustituirla cuando el grupo tenga el diseño definitivo.
class CompletedActivitiesScreen extends StatefulWidget {
  const CompletedActivitiesScreen({super.key});

  @override
  State<CompletedActivitiesScreen> createState() =>
      _CompletedActivitiesScreenState();
}

class _CompletedActivitiesScreenState extends State<CompletedActivitiesScreen> {
  // region Estado

  // Actividades ya hechas, ordenadas por fecha y hora.
  List<Activity> _completed = [];

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _error;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    _load();
  }

  // endregion

  // region Carga de datos

  // Pide las actividades del alumno a la API y se queda con las hechas.
  Future<void> _load() async {
    final session = context.read<Session>();
    final id = session.user?.id;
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
      final data = await session.api.getActivities(id);
      if (!mounted) return;
      setState(
            () => _completed = data
            .map(Activity.fromJson)
            .where((a) => a.done)
            .toList()
          ..sort(),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      // Datos que no tienen el formato esperado (por ejemplo, una fecha rara).
      debugPrint('Actividades con formato inesperado: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido leer las actividades.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        // Menú de alumno: centrado.
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(32, 16, 32, 48),
              children: [
                Semantics(
                  header: true,
                  child: Center(
                    child: PictoLabel(
                      picto: UiPictos.completed,
                      text: 'Tareas completadas',
                      style: text.headlineMedium,
                      textAlign: TextAlign.center,
                      pictoSize: 56,
                    ),
                  ),
                ),
                const SizedBox(height: 56),
                // Cargando, error, vacío o las tarjetas.
                ..._buildList(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Contenido bajo el título: cargando, error, vacío o la lista de tarjetas.
  List<Widget> _buildList() {
    final theme = Theme.of(context);
    final session = context.watch<Session>();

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
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 64),
              textStyle: theme.textTheme.titleLarge,
            ),
            onPressed: _load,
            child: const PictoLabel(
              picto: UiPictos.retry,
              text: 'Reintentar',
            ),
          ),
        ),
      ];
    }

    if (_completed.isEmpty) {
      // TODO: confirmar este texto con el grupo (no está en el prototipo).
      return [
        Center(
          child: PictoLabel(
            picto: UiPictos.nothing,
            text: 'Todavía no has completado ninguna tarea.',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
            direction: Axis.vertical,
            pictoSize: 72,
          ),
        ),
      ];
    }

    return [
      for (final activity in _completed) ...[
        // Sin botones: las tareas hechas solo se consultan.
        ActivityCard(
          activity: activity,
          showText: session.showText,
          showPictograms: session.showPictograms,
        ),
        const SizedBox(height: 36),
      ],
    ];
  }

// endregion
}