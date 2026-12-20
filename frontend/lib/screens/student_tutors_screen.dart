// ╔══════════════════════════════════════════════════════════════════╗
// ║                                                                  ║
// ║               P R O V I S I O N A L                              ║
// ║                                                                  ║
// ║   Esta pantalla NO está prototipada ni diseñada.                 ║
// ║   Es solo un marcador de sitio para que el router tenga          ║
// ║   un destino válido cuando entra un tutor (profesor/familiar).   ║
// ║                                                                  ║
// ║   TODO: sustituir por el diseño real cuando el grupo lo defina   ║
// ║         y la API tenga un endpoint de "mis alumnos".             ║
// ║                                                                  ║
// ╚══════════════════════════════════════════════════════════════════╝

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/app_user.dart';
import '../widgets/back_button.dart';
import '../state/session.dart';

/// HU-43: tutores asociados a un alumno (vista de administradora).
/// Asignar un tutor ya usa la API (POST /alum). PROVISIONAL: la API no tiene
/// endpoint para listar los tutores de un alumno ni para quitarlos, así que
/// la lista solo enseña los que se añaden en esta visita a la pantalla.
class StudentTutorsScreen extends StatefulWidget {
  /// Nombre del alumno cuyos tutores se muestran.
  final String studentName;
  /// Crea la pantalla de tutores para el alumno indicado.
  const StudentTutorsScreen({super.key, required this.studentName});

  @override
  State<StudentTutorsScreen> createState() => _StudentTutorsScreenState();
}

class _StudentTutorsScreenState extends State<StudentTutorsScreen> {
  // region Estado

  // Tutores añadidos en esta visita (no se pueden consultar los anteriores).
  final List<AppUser> _tutors = [];

  // true mientras se cargan los candidatos o se asigna un tutor.
  bool _busy = false;

  // endregion

  // region Lógica

  // Pide a la API todos los profesores y familiares (GET /users por rol).
  Future<List<AppUser>> _loadTutors(ApiClient api) async {
    final teachers = await api.getUsers(role: UserRole.teacher.apiName);
    final family = await api.getUsers(role: UserRole.family.apiName);
    return [...teachers, ...family].map(AppUser.fromJson).toList();
  }

  // Abre la hoja inferior para elegir un tutor y lo asigna con POST /alum.
  // PROVISIONAL: el boceto no dibuja este paso; cambiar cuando el
  // grupo lo diseñe.
  Future<void> _openAddSheet() async {
    // El id del alumno viene en la ruta: /admin/users/:id/tutors.
    final studentId = GoRouterState.of(context).pathParameters['id']!;
    final session = context.read<Session>();
    final messenger = ScaffoldMessenger.of(context);

    setState(() => _busy = true);
    try {
      final all = await _loadTutors(session.api);
      if (!mounted) return;

      // Quitamos los que ya se han añadido en esta visita.
      final added = _tutors.map((t) => t.id).toSet();
      final candidates = all.where((t) => !added.contains(t.id)).toList();

      final chosen = await showModalBottomSheet<AppUser>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _AddTutorSheet(candidates: candidates),
      );
      if (chosen == null || !mounted) return;

      await session.api.assignStudent(studentId: studentId, tutorId: chosen.id);
      if (!mounted) return;
      setState(() => _tutors.add(chosen));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${chosen.username} ya es tutor.')),
        );
    } on ApiException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: () => context.go('/admin')),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Tutores de ${widget.studentName}',
                    style: text.headlineMedium,
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 56),
                    ),
                    onPressed: _busy ? null : _openAddSheet,
                    icon: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add),
                    label: const Text('Añadir tutor'),
                  ),
                ),
                const SizedBox(height: 16),

                // Aviso: la API no deja consultar los tutores ya asignados.
                Text(
                  'Aquí solo aparecen los tutores que añadas ahora. '
                  'Los que ya tenía asignados no se pueden consultar todavía.',
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 16),

                for (final tutor in _tutors) ...[
                  _TutorCard(tutor: tutor),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // endregion
}

// region Hoja para añadir tutor

// Hoja inferior con buscador y lista de tutores que se pueden añadir.
class _AddTutorSheet extends StatefulWidget {
  final List<AppUser> candidates;
  const _AddTutorSheet({required this.candidates});

  @override
  State<_AddTutorSheet> createState() => _AddTutorSheetState();
}

class _AddTutorSheetState extends State<_AddTutorSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // Candidatos cuyo usuario contiene lo escrito en el buscador.
  List<AppUser> get _filtered {
    final query = _search.text.trim().toLowerCase();
    return widget.candidates
        .where((t) => t.username.toLowerCase().contains(query))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final list = _filtered;

    return SafeArea(
      child: Padding(
        // Sube la hoja cuando aparece el teclado.
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Añadir tutor', style: text.titleLarge),
              const SizedBox(height: 12),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Usuario...',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No hay tutores que se puedan añadir.',
                    style: text.bodyLarge,
                  ),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final t in list)
                        ListTile(
                          minTileHeight: 56,
                          leading: const Icon(Icons.person),
                          title: Text(t.username),
                          subtitle: Text(t.roleLabel),
                          onTap: () => Navigator.pop(context, t),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// endregion

// region Tarjeta de tutor

// Tarjeta de un tutor: foto, usuario y rol.
class _TutorCard extends StatelessWidget {
  final AppUser tutor;

  const _TutorCard({required this.tutor});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        // Pastel y sin contorno.
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // TODO: sustituir por la foto real del tutor (campo "foto").
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.person, size: 36, color: scheme.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tutor.username, style: text.titleMedium),
                const SizedBox(height: 4),
                // "Profesor" o "Familiar", como en el boceto.
                Text(tutor.roleLabel, style: text.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// endregion
