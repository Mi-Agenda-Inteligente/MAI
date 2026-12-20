import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../state/session.dart';
import 'student_personalization_screen.dart';

/// Pestaña "Ajustes" del alumno: aquí cambia su propia personalización
/// (confeti, tamaño de letra, tema y recordatorios). Solo la ven los alumnos
/// con la independencia en "Avanzado" (lo vigilan el router y la barra
/// inferior).
/// Primero pide sus opciones guardadas a GET /users/{id} y luego reutiliza la
/// pantalla de personalización en modo `embedded` (sin barra propia ni "Atrás").
/// Al guardar, las opciones se envían con POST /users/{id} y se aplican al
/// momento en la app (Session.updatePersonalization).
/// TODO: confirmar con el grupo el diseño de esta pestaña (no hay prototipo).
class StudentSettingsScreen extends StatefulWidget {
  /// Crea la pestaña de ajustes para cambiar la personalización del alumno.
  const StudentSettingsScreen({super.key});

  @override
  State<StudentSettingsScreen> createState() => _StudentSettingsScreenState();
}

class _StudentSettingsScreenState extends State<StudentSettingsScreen> {
  // region Estado

  // Opciones de personalización guardadas del alumno (null hasta cargarlas).
  Map<String, dynamic>? _initial;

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

  // Pide los datos del alumno (GET /users/{id}) y se queda con sus opciones
  // de personalización.
  Future<void> _load() async {
    final session = context.read<Session>();
    final id = session.user?.id;
    if (id == null) {
      setState(() {
        _loading = false;
        _error = 'No se ha podido saber quién eres.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await session.api.getUser(id);
      if (!mounted) return;
      setState(() => _initial = personalizationFromApi(data));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    // Con las opciones cargadas, se enseña la pantalla de personalización.
    if (!_loading && _error == null) {
      final session = context.read<Session>();
      final id = session.user!.id;

      return StudentPersonalizationScreen(
        embedded: true,
        args: PersonalizationArgs(
          username: session.displayName,
          confirmLabel: 'Guardar cambios',
          initialPersonalization: _initial,
          // Si falla (por ejemplo, un 403), la ApiException la muestra la
          // propia pantalla de personalización.
          onConfirm: (options) async {
            await session.api.updateUser(id, accessibilityOptions: options);
            // Se aplica al momento: tema, tamaño de letra, recordatorios...
            session.updatePersonalization(options);
          },
        ),
      );
    }

    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(_error!, style: theme.textTheme.titleMedium),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 56),
                      ),
                      onPressed: _load,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  // endregion
}
