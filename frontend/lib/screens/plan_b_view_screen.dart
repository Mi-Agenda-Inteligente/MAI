import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/plan_b.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import 'activity_form_screen.dart' show Picto, PictoImage;

/// Plan B de una actividad, tal y como lo ve el alumno (GET /act/planb/{id}):
/// primero los pictogramas, si hay, y después el título y la descripción.
class PlanBViewScreen extends StatefulWidget {
  /// Identificador del plan B que se muestra.
  final int planId;

  /// Crea la vista del plan B indicado.
  const PlanBViewScreen({super.key, required this.planId});

  @override
  State<PlanBViewScreen> createState() => _PlanBViewScreenState();
}

class _PlanBViewScreenState extends State<PlanBViewScreen> {
  // region Estado

  PlanB? _plan;
  bool _loading = true;
  String? _error;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    _load();
  }

  // endregion

  // region Datos

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final session = context.read<Session>();
    try {
      final data = await session.api.getPlanB(widget.planId);
      if (!mounted) return;
      setState(() => _plan = PlanB.fromJson(data));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Error al cargar el plan B: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar el plan B.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Vuelve a la pantalla anterior; si se entró por enlace directo (web) y no
  // hay pantalla anterior, al inicio del alumno.
  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      final reminders = context.read<Session>().reminders;
      context.go(reminders ? '/home' : '/agenda');
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: _back),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: _buildContent(),
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    final text = Theme.of(context).textTheme;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final plan = _plan;
    if (_error != null || plan == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                _error ?? 'No he podido cargar el plan B.',
                style: text.titleLarge,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _load, child: const Text('Reintentar')),
          ],
        ),
      );
    }

    final session = context.watch<Session>();
    final scheme = Theme.of(context).colorScheme;

    final hasPictos = session.showPictograms && plan.pictogramas.isNotEmpty;
    // El texto se enseña siempre que el alumno lo tenga activado o cuando no
    // hay pictogramas que enseñar, para que la pantalla nunca quede vacía.
    final showText = session.showText || !hasPictos;
    final hasName = showText && plan.nombre.isNotEmpty;
    final hasDescription = showText && plan.descripcion.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withAlpha(140),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Primero los pictogramas.
              if (hasPictos) ...[
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final id in plan.pictogramas)
                      PictoImage(picto: Picto.fromId(id), size: 96),
                  ],
                ),
                if (hasName || hasDescription) const SizedBox(height: 24),
              ],

              // Después el texto: título y descripción.
              if (hasName)
                Semantics(
                  header: true,
                  child: Text(plan.nombre, style: text.headlineMedium),
                ),
              if (hasName && hasDescription) ...[
                const SizedBox(height: 16),
                Divider(color: scheme.outlineVariant, height: 1),
                const SizedBox(height: 16),
              ],
              if (hasDescription)
                Text(plan.descripcion, style: text.titleLarge),
            ],
          ),
        ),
      ],
    );
  }

  // endregion
}
