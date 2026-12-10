import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/accessibility_personalization_options.dart';
import 'student_personalization_screen.dart';

// region Datos de entrada

// Lo que necesita la pantalla para funcionar. Quien la abre (el alta de un
// alumno o el cambio de rol a Alumno en la edición) decide qué hacer al
// confirmar. Llega por la ruta (`extra`), así que nada aparece en la dirección.
class AccessibilityArgs {
  // Nombre del alumno, para el texto de la pantalla.
  final String username;

  // Texto del botón de confirmar ("Crear alumno", "Guardar cambios"). Este
  // botón está en la última pantalla (personalización).
  final String confirmLabel;

  // Se ejecuta al confirmar en la última pantalla, con TODAS las opciones ya
  // elegidas (accesibilidad y personalización juntas, en el JSON de
  // `opciones_accesibilidad`). Si algo falla debe lanzar una ApiException:
  // su mensaje se muestra en pantalla.
  final Future<void> Function(Map<String, dynamic> options) onConfirm;

  // Valores con los que arranca cada desplegable, por clave de opción. Se
  // usa al editar un alumno que ya tiene opciones guardadas. Si es null,
  // todas empiezan en "Vacío".
  final Map<String, AccessibilityValue>? initialValues;

  // Valores con los que arranca la pantalla de personalización (por ejemplo,
  // {"confeti": false, "tema": "verde"}). Si es null, arranca con los valores
  // por defecto.
  final Map<String, dynamic>? initialPersonalization;

  const AccessibilityArgs({
    required this.username,
    required this.confirmLabel,
    required this.onConfirm,
    this.initialValues,
    this.initialPersonalization,
  });
}

// endregion

// Pantalla de opciones de accesibilidad de un alumno (paso 2). Se usa en dos
// sitios:
//  - alta de un alumno (la cuenta se crea al final, en personalización);
//  - al pasar un usuario a Alumno desde la edición (al final se guardan el
//    cambio de rol y las opciones).
// Todas las opciones son obligatorias: ninguna puede quedar en "Vacío".
// Además, "Alumno con pictogramas" y "Alumno con texto" no pueden estar
// ambos en "No": al menos uno debe estar activado.
// "Siguiente" abre la pantalla de personalización (paso 3). Con "Atrás" se
// vuelve a la pantalla anterior sin perder lo que se había escrito. Si al
// final se guarda, se cierra devolviendo `true`.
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

  String? _modalityError;

  // Valor elegido de cada opción, por su clave. Empiezan en "Vacío", salvo
  // que quien abre la pantalla pase valores iniciales (al editar un alumno
  // que ya tiene opciones guardadas).
  late final Map<String, AccessibilityValue> _values = {
    for (final option in accessibilityOptions)
      option.key:
      widget.args.initialValues?[option.key] ?? AccessibilityValue.empty,
  };

  // endregion

  // region Navegación

  // Valida que no quede ninguna opción en "Vacío", que al menos una de las
  // opciones de texto/pictogramas esté en "Sí", y abre la pantalla de
  // personalización. Allí es donde se confirma: se ejecuta lo que pidió quien
  // abrió esta pantalla, con las opciones de las dos pantallas juntas.
  Future<void> _next() async {
    final formValid = _formKey.currentState?.validate() ?? false;

    final pictosNo = _values['alumno_pictogramas'] == AccessibilityValue.no;
    final textNo = _values['alumno_texto'] == AccessibilityValue.no;
    final modalityError = (pictosNo && textNo)
        ? 'Debe estar activado al menos "Alumno con pictogramas" o "Alumno con texto".'
        : null;

    if (modalityError != _modalityError) {
      setState(() => _modalityError = modalityError);
    }

    if (!formValid || modalityError != null) return;

    // La ruta de personalización cuelga de la de esta pantalla (en cualquiera
    // de sus tres sitios de entrada), así que se construye a partir de ella.
    final path = GoRouterState.of(context).uri.path;

    final saved = await context.push<bool>(
      '$path/personalization',
      extra: PersonalizationArgs(
        username: widget.args.username,
        confirmLabel: widget.args.confirmLabel,
        initialPersonalization: widget.args.initialPersonalization,
        onConfirm: (personalization) => widget.args.onConfirm({
          ...accessibilityToApi(_values),
          ...personalization,
        }),
      ),
    );

    // Si se guardó, volvemos avisando de ello (la pantalla anterior lo
    // reenvía al listado).
    if (saved == true && mounted) context.pop(true);
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Opciones de accesibilidad')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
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

                    if (_modalityError != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _modalityError!,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    const SizedBox(height: 8),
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
          // Desplegable con Vacío y las dos respuestas (Capaz / No capaz o Sí / No).
          Expanded(
            flex: 3,
            child: Semantics(
              label: option.label,
              child: DropdownButtonFormField<AccessibilityValue>(
                value: _values[option.key],
                isExpanded: true,
                items: [
                  for (final v in AccessibilityValue.values)
                    DropdownMenuItem(
                      value: v,
                      child: Text(v.labelFor(option.kind)),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _values[option.key] = v;
                    if (option.key == 'alumno_pictogramas' ||
                        option.key == 'alumno_texto') {
                      _modalityError = null;
                    }
                  });
                },
                // "Vacío" no vale para continuar.
                validator: (v) => (v == null || v == AccessibilityValue.empty)
                    ? 'Elige ${option.kind.yesLabel} o${option.kind.noLabel}.'
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Botones de siguiente y volver atrás (altura mínima de 56 px).
  Widget _buildButtons() {
    return Row(
      children: [
        FilledButton(
          onPressed: _next,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          child: const Text('Siguiente'),
        ),
        const SizedBox(width: 12),
        TextButton(
          onPressed: () => context.pop(),
          style: TextButton.styleFrom(minimumSize: const Size(0, 56)),
          child: const Text('Atrás'),
        ),
      ],
    );
  }

// endregion
}