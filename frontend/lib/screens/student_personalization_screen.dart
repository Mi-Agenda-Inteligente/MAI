import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/accessibility_options.dart';
import '../state/session.dart';

// region Datos de entrada

// Lo que necesita la pantalla de personalización. Lo prepara la pantalla de
// accesibilidad y llega por la ruta (`extra`).
class PersonalizationArgs {
  // Nombre del alumno, para el texto de la pantalla.
  final String username;

  // Texto del botón de confirmar ("Crear alumno", "Guardar cambios").
  final String confirmLabel;

  // Se ejecuta al confirmar, con las opciones de personalización elegidas
  // aquí (de momento, vacías). La pantalla de accesibilidad ya les suma las
  // suyas antes de llamar a quien abrió el flujo. Si algo falla debe lanzar
  // una ApiException: su mensaje se muestra en pantalla.
  final Future<void> Function(Map<String, dynamic> options) onConfirm;

  const PersonalizationArgs({
    required this.username,
    required this.confirmLabel,
    required this.onConfirm,
  });
}

// endregion

// Pantalla de opciones de personalización de un alumno (paso 3 y último).
// Aquí se confirma: se crea la cuenta o se guardan los cambios.
// Es la parte a la que también tendrá acceso el propio alumno (pendiente de
// hacer cuando exista su pantalla de inicio).
// De momento las opciones solo se muestran, sin control para elegir.
// Al confirmar se cierra devolviendo `true`; con "Atrás" se vuelve a
// accesibilidad sin perder lo elegido.
class StudentPersonalizationScreen extends StatefulWidget {
  final PersonalizationArgs args;

  const StudentPersonalizationScreen({super.key, required this.args});

  @override
  State<StudentPersonalizationScreen> createState() =>
      _StudentPersonalizationScreenState();
}

class _StudentPersonalizationScreenState
    extends State<StudentPersonalizationScreen> {
  // region Estado

  // Mientras se envía, el botón enseña una ruedecita.
  bool _saving = false;

  // Mensaje de error de la API (null = sin error).
  String? _error;

  // endregion

  // region Envío

  // Ejecuta lo que pida quien abrió el flujo (crear el alumno o guardar el
  // cambio de rol) y cierra avisando de que se ha guardado.
  Future<void> _confirm() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    final session = context.read<Session>();

    try {
      // TODO: cuando las opciones de personalización se puedan elegir, aquí
      //  va su JSON en lugar de un mapa vacío.
      await widget.args.onConfirm(const {});
      if (!mounted) return;
      context.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Opciones de personalización')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Personalización de ${widget.args.username}. Estas '
                        'opciones todavía no se pueden elegir.',
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 24),

                  // Una fila por opción: nombre y aviso al lado.
                  for (final option in personalizationOptions)
                    _buildOption(option),

                  const SizedBox(height: 8),
                  if (_error != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  _buildButtons(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Una opción: su nombre a la izquierda y, a la derecha, el aviso de que
  // todavía no se puede elegir (aquí irá el control de cada una).
  Widget _buildOption(AccessibilityOption option) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(option.label, style: theme.textTheme.titleMedium),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 3,
            child: Text('Próximamente', style: theme.textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }

  // Botones de confirmar y volver atrás (altura mínima de 56 px).
  Widget _buildButtons() {
    return Row(
      children: [
        FilledButton(
          onPressed: _saving ? null : _confirm,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          child: _saving
              ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
              : Text(widget.args.confirmLabel),
        ),
        const SizedBox(width: 12),
        TextButton(
          onPressed: _saving ? null : () => context.pop(),
          style: TextButton.styleFrom(minimumSize: const Size(0, 56)),
          child: const Text('Atrás'),
        ),
      ],
    );
  }

// endregion
}