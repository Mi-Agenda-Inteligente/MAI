import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/accessibility_personalization_options.dart';
import '../widgets/back_button.dart';

// region Datos de entrada

/// Lo que necesita la pantalla para funcionar. Quien la abre (el alta de un
/// alumno o el cambio de rol a Alumno en la edición) decide qué hacer al
/// confirmar. Llega por la ruta (`extra`), así que nada aparece en la dirección.
class AccessibilityArgs {
  /// Nombre del alumno, para el texto de la pantalla.
  final String username;

  /// Texto del botón de confirmar ("Crear alumno", "Guardar cambios"). Este
  /// botón está en la última pantalla (personalización).
  final String confirmLabel;

  /// Se ejecuta al confirmar en la última pantalla, con TODAS las opciones ya
  /// elegidas (accesibilidad y personalización juntas, en el JSON de
  /// `opciones_accesibilidad`). Si algo falla debe lanzar una ApiException:
  /// su mensaje se muestra en pantalla.
  final Future<void> Function(Map<String, dynamic> options) onConfirm;

  /// Valores con los que arranca cada desplegable, por clave de opción. Se
  /// usa al editar un alumno que ya tiene opciones guardadas. Si es null,
  /// todas empiezan en "Vacío".
  final Map<String, AccessibilityValue>? initialValues;

  /// Valores con los que arranca la pantalla de personalización (por ejemplo,
  /// {"confeti": false, "tema": "verde"}). Si es null, arranca con los valores
  /// por defecto.
  final Map<String, dynamic>? initialPersonalization;

  /// Crea los argumentos de la pantalla de accesibilidad.
  const AccessibilityArgs({
    required this.username,
    required this.confirmLabel,
    required this.onConfirm,
    this.initialValues,
    this.initialPersonalization,
  });
}

// endregion

/// Pantalla de opciones de accesibilidad de un alumno (paso 2). Se usa en dos
/// sitios:
///  - alta de un alumno (la cuenta se crea al final, en personalización);
///  - al pasar un usuario a Alumno desde la edición (al final se guardan el
///    cambio de rol y las opciones).
/// Todas las opciones son obligatorias: ninguna puede quedar en "Vacío".
/// "Siguiente" abre la pantalla de personalización (paso 3). Con "Atrás" se
/// vuelve a la pantalla anterior sin perder lo que se había escrito. Si al
/// final se guarda, se cierra devolviendo `true`.
class StudentAccessibilityScreen extends StatefulWidget {
  /// Argumentos con el alumno y las opciones iniciales.
  final AccessibilityArgs args;

  /// Crea la pantalla de opciones de accesibilidad.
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

  // endregion

  // region Navegación

  // Valida que no quede ninguna opción en "Vacío" y abre la pantalla de
  // personalización. Allí es donde se confirma: se ejecuta lo que pidió quien
  // abrió esta pantalla, con las opciones de las dos pantallas juntas.
  Future<void> _next() async {
    final formValid = _formKey.currentState?.validate() ?? false;
    if (!formValid) return;

    // La ruta de personalización cuelga de la de esta pantalla (en cualquiera
    // de sus tres sitios de entrada), así que se construye a partir de ella.
    final path = GoRouterState.of(context).uri.path;
    final lessStimuli = _values['menos_estimulos'] == AccessibilityValue.yes;
    final highContrast = _values['contraste_alto'] == AccessibilityValue.yes;

    final saved = await context.push<bool>(
      '$path/personalization',
      extra: PersonalizationArgs(
        username: widget.args.username,
        confirmLabel: widget.args.confirmLabel,
        initialPersonalization: widget.args.initialPersonalization,
        lessStimuli: lessStimuli,
        highContrast: highContrast,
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
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: () => context.pop()),
        title: const Text('Opciones de accesibilidad'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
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

                    // Una fila por opción: nombre y desplegable al lado, más su
                    // descripción debajo.
                    for (final option in accessibilityOptions)
                      _buildOption(option),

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

  // Una opción: su nombre a la izquierda, el desplegable a la derecha y su
  // descripción debajo.
  Widget _buildOption(AccessibilityOption option) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Nombre de la opción (baja 16 px para alinearse con el desplegable).
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(option.label, style: theme.textTheme.titleMedium),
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
                      setState(() => _values[option.key] = v);
                    },
                    // "Vacío" no vale para continuar.
                    validator: (v) =>
                        (v == null || v == AccessibilityValue.empty)
                        ? 'Elige ${option.kind.yesLabel} o ${option.kind.noLabel}.'
                        : null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            option.description,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          // Si la opción explica cada respuesta (como el nivel de
          // independencia), se muestran las dos siempre, para que se sepa qué
          // significa cada una antes de elegir. La elegida se resalta.
          if (option.yesHelp != null && option.noHelp != null) ...[
            const SizedBox(height: 10),
            _buildLevelHelp(
              title: option.kind.yesLabel,
              help: option.yesHelp!,
              selected: _values[option.key] == AccessibilityValue.yes,
            ),
            const SizedBox(height: 8),
            _buildLevelHelp(
              title: option.kind.noLabel,
              help: option.noHelp!,
              selected: _values[option.key] == AccessibilityValue.no,
            ),
          ],
        ],
      ),
    );
  }

  // Explicación de una respuesta: su nombre en negrita y qué implica. Va en un
  // recuadro suave, con el borde marcado cuando es la respuesta elegida.
  Widget _buildLevelHelp({
    required String title,
    required String help,
    required bool selected,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: selected
            ? scheme.secondaryContainer
            : scheme.surfaceContainerHighest.withAlpha(120),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? scheme.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$title: ',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: help),
          ],
        ),
        style: theme.textTheme.bodyMedium,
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