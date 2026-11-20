import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/accessibility_options.dart';
import '../state/session.dart';

// region Datos de entrada

// Lo que necesita la pantalla para funcionar. Quien la abre (el alta de un
// alumno o el cambio de rol a Alumno en la edición) decide qué hacer al
// confirmar. Llega por la ruta (`extra`), así que nada aparece en la dirección.
class AccessibilityArgs {
  // Nombre del alumno, para el texto de la pantalla.
  final String username;

  // Texto del botón de confirmar ("Crear alumno", "Guardar cambios").
  final String confirmLabel;

  // Se ejecuta al confirmar, con las opciones ya elegidas (el JSON de
  // `opciones_accesibilidad`). Si algo falla debe lanzar una ApiException:
  // su mensaje se muestra en pantalla.
  final Future<void> Function(Map<String, dynamic> options) onConfirm;

  // Valores con los que arranca cada desplegable, por clave de opción. Se
  // usa al editar un alumno que ya tiene opciones guardadas. Si es null,
  // todas empiezan en "Vacío".
  final Map<String, AccessibilityValue>? initialValues;

  const AccessibilityArgs({
    required this.username,
    required this.confirmLabel,
    required this.onConfirm,
    this.initialValues,
  });
}

// endregion

// Pantalla de opciones de accesibilidad de un alumno. Se usa en dos sitios:
//  - segundo paso del alta de un alumno (la cuenta se crea aquí);
//  - al pasar un usuario a Alumno desde la edición (aquí se guardan el cambio
//    de rol y las opciones).
// Todas las opciones son obligatorias: ninguna puede quedar en "Vacío".
// Al confirmar se cierra devolviendo `true`; con "Atrás" se vuelve a la
// pantalla anterior sin perder lo que se había escrito.
class StudentAccessibilityScreen extends StatefulWidget {
  final AccessibilityArgs args;

  const StudentAccessibilityScreen({super.key, required this.args});

  @override
  State<StudentAccessibilityScreen> createState() =>
      _StudentAccessibilityScreenState();
}

class _StudentAccessibilityScreenState
    extends State<StudentAccessibilityScreen> {
  // region Estado

  final _formKey = GlobalKey<FormState>();

  // Valor elegido de cada opción, por su clave. Empiezan en "Vacío", salvo
  // que quien abre la pantalla pase valores iniciales (al editar un alumno
  // que ya tiene opciones guardadas).
  late final Map<String, AccessibilityValue> _values = {
    for (final option in accessibilityOptions)
      option.key:
      widget.args.initialValues?[option.key] ?? AccessibilityValue.empty,
  };

  // Mientras se envía, el botón enseña una ruedecita.
  bool _saving = false;

  // Mensaje de error de la API (null = sin error).
  String? _error;

  // endregion

  // region Envío

  // Valida que no quede ninguna opción en "Vacío" y ejecuta lo que pida quien
  // abrió la pantalla (crear el alumno o guardar el cambio de rol).
  Future<void> _confirm() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    final session = context.read<Session>();

    try {
      await widget.args.onConfirm(accessibilityToApi(_values));
      if (!mounted) return;
      // Volvemos avisando de que se ha guardado (la pantalla anterior lo
      // reenvía al listado).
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
      appBar: AppBar(title: const Text('Opciones de accesibilidad')),
      body: SafeArea(
        // Regla general: menús de tutor/admin alineados a la izquierda.
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Elige las opciones de accesibilidad de '
                          '${widget.args.username}. Hay que elegir un valor '
                          'en todas antes de continuar.',
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 24),

                    // Una fila por opción: nombre y desplegable al lado.
                    for (final option in accessibilityOptions)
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
      ),
    );
  }

  // Una opción: su nombre a la izquierda y el desplegable a la derecha.
  Widget _buildOption(AccessibilityOption option) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Nombre de la opción (baja 16 px para alinearse con el desplegable).
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                option.label,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          const SizedBox(width: 16),
          // Desplegable con Vacío, Capaz y No capaz.
          Expanded(
            flex: 3,
            child: Semantics(
              label: option.label,
              child: DropdownButtonFormField<AccessibilityValue>(
                value: _values[option.key],
                isExpanded: true,
                items: [
                  for (final v in AccessibilityValue.values)
                    DropdownMenuItem(value: v, child: Text(v.label)),
                ],
                onChanged: _saving
                    ? null
                    : (v) {
                  if (v != null) setState(() => _values[option.key] = v);
                },
                // "Vacío" no vale para continuar.
                validator: (v) => (v == null || v == AccessibilityValue.empty)
                    ? 'Elige Capaz o No capaz.'
                    : null,
              ),
            ),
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