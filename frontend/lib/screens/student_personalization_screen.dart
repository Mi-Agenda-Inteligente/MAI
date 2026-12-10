import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../state/session.dart';
import '../theme/app_themes.dart';

// region Datos de entrada

// Lo que necesita la pantalla de personalización. Lo prepara la pantalla de
// accesibilidad y llega por la ruta (`extra`).
class PersonalizationArgs {
  // Nombre del alumno, para el texto de la pantalla.
  final String username;

  // Texto del botón de confirmar ("Crear alumno", "Guardar cambios").
  final String confirmLabel;

  // Se ejecuta al confirmar, con las opciones de personalización elegidas
  // aquí (confeti, tamaño de letra, tema y recordatorios). La pantalla de
  // accesibilidad ya les suma las suyas antes de llamar a quien abrió el flujo.
  // Si algo falla debe lanzar una ApiException: su mensaje se muestra en pantalla.
  final Future<void> Function(Map<String, dynamic> options) onConfirm;

  // Valores con los que arranca la pantalla, por clave de opción (por ejemplo,
  // {"confeti": false, "tema": "verde"}). Se usa al editar un alumno que ya
  // los tiene guardados. Si es null, o falta una clave, se usa el valor por
  // defecto (confeti desactivado, letra normal, tema azul, recordatorios activos).
  final Map<String, dynamic>? initialPersonalization;

  const PersonalizationArgs({
    required this.username,
    required this.confirmLabel,
    required this.onConfirm,
    this.initialPersonalization,
  });
}

// endregion

// Pantalla de opciones de personalización de un alumno (paso 3 y último).
// Aquí se confirma: se crea la cuenta o se guardan los cambios.
// Es la parte a la que también tendrá acceso el propio alumno (pendiente de
// hacer cuando exista su pantalla de inicio).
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

  // Confeti al completar una tarea. Por defecto, desactivado.
  late bool _confetti =
      (widget.args.initialPersonalization?[confettiKey] as bool?) ?? false;

  // Letra grande en toda la app. Por defecto, tamaño normal.
  late bool _largeText =
      (widget.args.initialPersonalization?[largeTextKey] as bool?) ?? false;

  // Recordatorios / pantalla de inicio. Por defecto, activado.
  late bool _reminders =
      (widget.args.initialPersonalization?[remindersKey] as bool?) ?? true;

  // Tema de color (id de `appThemes`). Por defecto, el azul.
  late String _themeId = themeById(
    widget.args.initialPersonalization?[themeKey] as String?,
  ).id;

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
      await widget.args.onConfirm({
        confettiKey: _confetti,
        largeTextKey: _largeText,
        themeKey: _themeId,
        remindersKey: _reminders,
      });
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
                    'Personalización de ${widget.args.username}.',
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 24),

                  // Una fila por opción: nombre y control al lado. Bajo el
                  // tamaño de letra y el tema, una vista previa.
                  for (final option in personalizationOptions) ...[
                    _buildOption(option),
                    if (option.key == largeTextKey) _buildTextPreview(),
                    if (option.key == themeKey) _buildThemePreview(),
                  ],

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

  // Una opción: su nombre a la izquierda y, a la derecha, su control.
  Widget _buildOption(AccessibilityOption option) {
    final Widget control = switch (option.key) {
      confettiKey => _buildSwitch(
        label: option.label,
        value: _confetti,
        onText: 'Activado',
        offText: 'Desactivado',
        onChanged: (v) => setState(() => _confetti = v),
      ),
      largeTextKey => _buildSwitch(
        label: option.label,
        value: _largeText,
        onText: 'Grande',
        offText: 'Normal',
        onChanged: (v) => setState(() => _largeText = v),
      ),
      themeKey => _buildThemeDropdown(option.label),
      remindersKey => _buildSwitch(
        label: option.label,
        value: _reminders,
        onText: 'Activado',
        offText: 'Desactivado',
        onChanged: (v) => setState(() => _reminders = v),
      ),
      _ => const SizedBox.shrink(),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              option.label,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(flex: 3, child: control),
        ],
      ),
    );
  }

  // Interruptor con su texto al lado ("Activado" / "Desactivado", "Normal" /
  // "Grande"...). El lector de pantalla anuncia el nombre de la opción en el
  // propio interruptor, y el texto de al lado no se lee dos veces.
  Widget _buildSwitch({
    required String label,
    required bool value,
    required String onText,
    required String offText,
    required ValueChanged<bool> onChanged,
  }) {
    final theme = Theme.of(context);

    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: label,
            child: Switch(value: value, onChanged: _saving ? null : onChanged),
          ),
          const SizedBox(width: 12),
          ExcludeSemantics(
            child: Text(
              value ? onText : offText,
              style: theme.textTheme.bodyLarge,
            ),
          ),
        ],
      ),
    );
  }

  // Vista previa del tamaño de letra elegido. Solo cambia este recuadro: la
  // letra del resto de la pantalla (y de quien está editando) no se toca.
  Widget _buildTextPreview() {
    final theme = Theme.of(context);
    final scale = _largeText ? largeTextScale : 1.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withAlpha(90),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            'Así se verá el texto de ${widget.args.username}.',
            style: theme.textTheme.bodyLarge,
          ),
        ),
      ),
    );
  }

  // Desplegable con los temas. Cada uno lleva delante un círculo de su color.
  Widget _buildThemeDropdown(String label) {
    return Semantics(
      label: label,
      child: DropdownButtonFormField<String>(
        value: _themeId,
        isExpanded: true,
        items: [
          for (final t in appThemes)
            DropdownMenuItem(
              value: t.id,
              child: Row(
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: t.seed,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(t.label),
                ],
              ),
            ),
        ],
        onChanged: _saving
            ? null
            : (v) {
          if (v != null) setState(() => _themeId = v);
        },
      ),
    );
  }

  // Vista previa del tema elegido: un recuadro y un botón con sus colores.
  // Solo cambia este recuadro: la app de quien está editando no se toca. No
  // se lee con el lector de pantalla (el botón es solo de adorno).
  Widget _buildThemePreview() {
    final scheme = ColorScheme.fromSeed(seedColor: themeById(_themeId).seed);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ExcludeSemantics(
        child: Theme(
          data: Theme.of(context).copyWith(colorScheme: scheme),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Así se verán los colores.',
                  style: TextStyle(
                    fontSize: 18,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                FilledButton(onPressed: () {}, child: const Text('Botón')),
              ],
            ),
          ),
        ),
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