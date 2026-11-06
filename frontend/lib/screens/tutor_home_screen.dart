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
import '../state/session.dart';

// Inicio del tutor (profesor o familiar): lista de sus alumnos.
// Desde aquí entra a las actividades de cada uno (HU-31).
class TutorHomeScreen extends StatefulWidget {
  const TutorHomeScreen({super.key});

  @override
  State<TutorHomeScreen> createState() => _TutorHomeScreenState();
}

class _TutorHomeScreenState extends State<TutorHomeScreen> {
  // region Estado

  // Alumnos del tutor, cargados de la API.
  List<AppUser> _students = [];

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

  // Pide los alumnos a GET /alum. El formato es el mismo que el de GET /users.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = context.read<Session>().api;
      final data = await api.getStudents();
      if (!mounted) return;
      setState(() => _students = data.map(AppUser.fromJson).toList());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) context.read<Session>().logout();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Abre el formulario de alta de alumnos (HU-59). Si se creó la cuenta,
  // el formulario devuelve true y se avisa de que falta la asignación.
  Future<void> _addStudent() async {
    final created = await context.push<bool>('/tutor/users/new');
    if (created == true && mounted) {
      _load();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: Colors.green.shade700,
            duration: const Duration(seconds: 6),
            content: Semantics(
              liveRegion: true,
              child: const Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: Colors.white,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Alumno creado correctamente. Se te ha asignado automáticamente',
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

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        actions: [
          // Cierra la sesión y el router vuelve al login.
          TextButton(onPressed: session.logout, child: const Text('Salir')),
        ],
      ),
      body: SafeArea(
        // Regla general: menús de tutor/admin alineados a la izquierda.
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Hola, ${session.displayName}',
                        style: text.headlineMedium,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                    child: Text('Tus alumnos', style: text.titleMedium),
                  ),
                  // Solo los profesores pueden crear cuentas de alumnos (HU-59).
                  if (session.isTeacher)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                      child: FilledButton.icon(
                        onPressed: _addStudent,
                        icon: const Icon(Icons.person_add),
                        label: const Text('Añadir alumno'),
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

  // Contenido principal: cargando, error, vacío o la lista.
  Widget _buildBody() {
    final theme = Theme.of(context);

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
              child: Text(_error!, style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _load, child: const Text('Reintentar')),
          ],
        ),
      );
    }

    if (_students.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Todavía no tienes alumnos asignados.',
          style: theme.textTheme.titleMedium,
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
      itemCount: _students.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _StudentCard(student: _students[i]),
    );
  }

// endregion
}

// region Tarjeta de alumno

// Una tarjeta de la lista: datos a la izquierda y botón "Tareas" a la derecha.
class _StudentCard extends StatelessWidget {
  final AppUser student;
  const _StudentCard({required this.student});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        // Pastel y sin contorno, igual que las tarjetas del listado de usuarios.
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Alumno: ${student.username}', style: text.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Clase: ${student.className ?? 'ninguna'}',
                  style: text.bodyLarge,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Abre las actividades del alumno (el nombre viaja en `extra`).
          FilledButton.tonal(
            onPressed: () => context.go(
              '/tutor/students/${student.id}/activities',
              extra: student.username,
            ),
            child: const Text('Tareas'),
          ),
        ],
      ),
    );
  }
}

// endregion