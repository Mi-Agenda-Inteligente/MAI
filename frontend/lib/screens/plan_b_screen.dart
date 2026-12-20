import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/plan_b.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import 'activity_form_screen.dart' show Picto, PictoImage;
import 'plan_b_form_screen.dart';

/// Lista de los planes B del tutor (GET /act/planb), con botones para
/// añadir, editar y eliminar.
class PlanBScreen extends StatefulWidget {
  /// Crea la pantalla del listado de planes B.
  const PlanBScreen({super.key});

  @override
  State<PlanBScreen> createState() => _PlanBScreenState();
}

class _PlanBScreenState extends State<PlanBScreen> {
  // region Estado

  List<PlanB> _plans = [];
  bool _loading = true;
  String? _error;

  // Id del plan que se está eliminando (bloquea sus botones).
  int? _deletingId;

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
      final data = await session.api.getPlansB();
      final plans = data.map(PlanB.fromJson).toList()
        ..sort(
          (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
        );
      if (!mounted) return;
      setState(() => _plans = plans);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) session.logout();
    } catch (e) {
      debugPrint('Error al cargar los planes B: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar los planes B.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Abre el formulario (alta si `plan` es null). Si se guardó, recarga.
  Future<void> _openForm([PlanB? plan]) async {
    final saved = await context.push<bool>(
      '/tutor/planb/form',
      extra: PlanBFormArgs(plan: plan),
    );
    if (saved == true && mounted) {
      _showMessage(plan == null ? 'Plan B creado.' : 'Plan B guardado.');
      _load();
    }
  }

  Future<void> _delete(PlanB plan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar plan B'),
        content: Text(
          '¿Eliminar "${plan.nombre}"? Las actividades que lo usaban se '
          'conservan, pero se quedarán sin plan B.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final session = context.read<Session>();
    setState(() => _deletingId = plan.id);
    try {
      await session.api.deletePlanB(plan.id);
      if (!mounted) return;
      _showMessage('Plan B eliminado.');
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      _showMessage(e.message, error: true);
      if (e.isUnauthorized) session.logout();
    } finally {
      if (mounted) setState(() => _deletingId = null);
    }
  }

  // Aviso en la parte de abajo de la pantalla (verde = bien, rojo = error).
  void _showMessage(String message, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
          duration: const Duration(seconds: 6),
          content: Semantics(
            liveRegion: true,
            child: Row(
              children: [
                Icon(
                  error ? Icons.error_outline : Icons.check_circle_outline,
                  color: Colors.white,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(message)),
              ],
            ),
          ),
        ),
      );
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/tutor'),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: _buildContent(),
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    final theme = Theme.of(context);
    final text = theme.textTheme;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(_error!, style: text.titleMedium),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _load, child: const Text('Reintentar')),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Tus planes B', style: text.headlineMedium),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add),
              label: const Text('Añadir plan B'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_plans.isEmpty)
          Text('Todavía no has creado ningún plan B.', style: text.titleMedium)
        else
          for (final plan in _plans) ...[
            _PlanBCard(
              plan: plan,
              busy: _deletingId == plan.id,
              onEdit: () => _openForm(plan),
              onDelete: () => _delete(plan),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  // endregion
}

// region Tarjeta de plan B

class _PlanBCard extends StatelessWidget {
  final PlanB plan;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _PlanBCard({
    required this.plan,
    required this.busy,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(plan.nombre, style: text.titleMedium),
                if (plan.descripcion.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(plan.descripcion, style: text.bodyLarge),
                ],
                if (plan.pictogramas.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final id in plan.pictogramas)
                        PictoImage(picto: Picto.fromId(id), size: 56),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            tooltip: 'Editar ${plan.nombre}',
            icon: const Icon(Icons.edit),
            onPressed: busy ? null : onEdit,
          ),
          IconButton(
            tooltip: 'Eliminar ${plan.nombre}',
            icon: busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.delete_outline),
            onPressed: busy ? null : onDelete,
          ),
        ],
      ),
    );
  }
}

// endregion
