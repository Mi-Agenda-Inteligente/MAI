import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';

/// Pantalla de administración para gestionar los tipos de menú disponibles.
class MenuTypesScreen extends StatefulWidget {
  /// Crea la pantalla de tipos de menú.
  const MenuTypesScreen({super.key});

  @override
  State<MenuTypesScreen> createState() => _MenuTypesScreenState();
}

class _MenuTypesScreenState extends State<MenuTypesScreen> {
  List<String> _menuTypes = [];
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  final _newController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _newController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<Session>().api;
      final types = await api.getMenuTypes();
      if (!mounted) return;
      setState(() => _menuTypes = List<String>.from(types));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.isUnauthorized) context.read<Session>().logout();
    } catch (e) {
      debugPrint('Error al cargar tipos de menú: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido cargar los tipos de menú.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addMenuType() async {
    final name = _newController.text.trim();
    if (name.isEmpty || _submitting) return;

    setState(() => _submitting = true);
    final session = context.read<Session>();

    try {
      await session.api.createMenuType(name);
      if (!mounted) return;
      _newController.clear();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Tipo de menú "$name" añadido.')),
        );
    } on ApiException catch (e) {
      if (!mounted) return;
      _showSnackError(e, session);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _editMenuType(String oldId) async {
    final controller = TextEditingController(text: oldId);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Editar tipo de menú'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nombre del tipo de menú',
          ),
          onSubmitted: (value) => Navigator.pop(ctx, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    // Retrasamos el dispose para que no choque con la animación de cierre del AlertDialog.
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());

    if (newName == null || newName.isEmpty || newName == oldId || !mounted) {
      return;
    }

    setState(() => _submitting = true);
    final session = context.read<Session>();

    try {
      await session.api.renameMenuType(oldId, newName);
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Tipo de menú actualizado a "$newName".')),
        );
    } on ApiException catch (e) {
      if (!mounted) return;
      _showSnackError(e, session);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _deleteMenuType(String typeId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar tipo de menú'),
        content: Text('¿Seguro que quieres eliminar "$typeId"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    final session = context.read<Session>();

    try {
      await session.api.deleteMenuType(typeId);
      if (!mounted) return;
      setState(() => _menuTypes.remove(typeId));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Tipo de menú "$typeId" eliminado.')),
        );
    } on ApiException catch (e) {
      if (!mounted) return;
      _showSnackError(e, session);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSnackError(ApiException e, Session session) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    if (e.isUnauthorized) session.logout();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Gestión de menús'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 4),
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Tipos de menú disponibles',
                      style: text.headlineMedium,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Text(
                    'Añade, edita o elimina los tipos de menú disponibles en el centro.',
                    style: text.bodyLarge,
                  ),
                ),

                // Añadir nuevo tipo de menú
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _newController,
                          enabled: !_submitting,
                          textCapitalization: TextCapitalization.sentences,
                          onSubmitted: (_) => _addMenuType(),
                          decoration: const InputDecoration(
                            labelText: 'Nuevo tipo de menú',
                            hintText:
                                'Ej: Hiposódica, Sin gluten, Triturada...',
                            prefixIcon: Icon(Icons.restaurant_menu),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: _submitting ? null : _addMenuType,
                        icon: const Icon(Icons.add),
                        label: const Text('Añadir'),
                      ),
                    ],
                  ),
                ),

                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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

    if (_menuTypes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Todavía no hay tipos de menú configurados.',
          style: text.titleMedium,
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      itemCount: _menuTypes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final typeId = _menuTypes[i];
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withAlpha(110),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Icon(Icons.local_dining, color: scheme.primary, size: 26),
              const SizedBox(width: 16),
              Expanded(child: Text(typeId, style: text.titleMedium)),
              IconButton.filledTonal(
                tooltip: 'Editar "$typeId"',
                onPressed: _submitting ? null : () => _editMenuType(typeId),
                icon: const Icon(Icons.edit_outlined),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Eliminar "$typeId"',
                style: IconButton.styleFrom(foregroundColor: scheme.error),
                onPressed: _submitting ? null : () => _deleteMenuType(typeId),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        );
      },
    );
  }
}
