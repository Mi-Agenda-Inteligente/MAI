import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/plan_b.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import 'activity_form_screen.dart' show Picto, PictoField;

// region Datos de entrada

/// Argumentos de entrada para crear o editar un plan B.
class PlanBFormArgs {
  /// Plan B que se edita. Si es null, el formulario es de alta.
  final PlanB? plan;

  /// Crea los argumentos con el plan B opcional que se edita.
  const PlanBFormArgs({this.plan});
}

// endregion

/// Formulario para crear o editar un plan B (POST /act/planb y
/// POST /act/planb/{id}). Devuelve true al volver si se guardó.
class PlanBFormScreen extends StatefulWidget {
  /// Plan B que se edita, o null para crear uno nuevo.
  final PlanB? plan;

  /// Crea el formulario de plan B para el plan indicado.
  const PlanBFormScreen({super.key, this.plan});

  @override
  State<PlanBFormScreen> createState() => _PlanBFormScreenState();
}

class _PlanBFormScreenState extends State<PlanBFormScreen> {
  // region Estado

  final _name = TextEditingController();
  final _description = TextEditingController();
  List<Picto> _pictos = [];

  // Mientras guarda se bloquean los botones.
  bool _saving = false;

  // Mensaje de error: de validación o de la API (null = sin error).
  String? _error;

  bool get _editing => widget.plan != null;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    final p = widget.plan;
    if (p != null) {
      _name.text = p.nombre;
      _description.text = p.descripcion;
      _pictos = p.pictogramas.map(Picto.fromId).toList();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  // endregion

  // region Guardar

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Ponle un nombre al plan B.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final api = context.read<Session>().api;
      final pictogramas = _pictos.map((p) => p.id).toList();
      final existing = widget.plan;
      if (existing == null) {
        await api.createPlanB(
          nombre: name,
          descripcion: _description.text.trim(),
          pictogramas: pictogramas,
        );
      } else {
        await api.updatePlanB(
          existing.id,
          nombre: name,
          descripcion: _description.text.trim(),
          pictogramas: pictogramas,
        );
      }
      if (!mounted) return;
      context.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) context.read<Session>().logout();
    } catch (e) {
      debugPrint('Error al guardar el plan B: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido guardar el plan B.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: _saving ? null : () => context.pop()),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(32),
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    _editing ? 'Editar plan B' : 'Nuevo plan B',
                    style: text.headlineMedium,
                  ),
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _name,
                  maxLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  style: text.bodyLarge,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _description,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  style: text.bodyLarge,
                  decoration: const InputDecoration(
                    labelText: 'Descripción (opcional)',
                  ),
                ),
                const SizedBox(height: 16),
                PictoField(
                  label: 'Pictogramas (opcional)',
                  pictos: _pictos,
                  onPictosChanged: (list) => setState(() => _pictos = list),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 24),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: text.titleMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 32),
                Row(
                  children: [
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 3),
                            )
                          : const Text('Guardar'),
                    ),
                    const SizedBox(width: 12),
                    TextButton(
                      onPressed: _saving ? null : () => context.pop(),
                      child: const Text('Cancelar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // endregion
}
