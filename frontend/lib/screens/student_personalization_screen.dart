import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../state/session.dart';
import '../theme/app_themes.dart';
import '../widgets/back_button.dart';

/// Pantalla de opciones de personalización de un alumno (paso 3 y último).
/// Aquí se confirma: se crea la cuenta o se guardan los cambios.
/// Es la parte a la que también tendrá acceso el propio alumno (pendiente de
/// hacer cuando exista su pantalla de inicio).
/// Al confirmar se cierra devolviendo `true`; con "Atrás" se vuelve a
/// accesibilidad sin perder lo elegido.
class StudentPersonalizationScreen extends StatefulWidget {
  /// Argumentos con el alumno y las opciones iniciales.
  final PersonalizationArgs args;

  /// true = la pantalla va dentro de una pestaña (la de "Ajustes" del alumno):
  /// sin barra superior propia, sin botón "Atrás" y, al guardar, se queda en
  /// la pantalla y avisa en lugar de cerrarse.
  final bool embedded;

  /// Crea la pantalla de personalización del alumno.
  const StudentPersonalizationScreen({
    super.key,
    required this.args,
    this.embedded = false,
  });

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

  // Opción que se está viendo en el modo `embedded` (0 = la primera).
  int _page = 0;

  // Confeti al completar una tarea. Por defecto, desactivado.
  late bool _confetti =
      (widget.args.initialPersonalization?[confettiKey] as bool?) ?? false;

  // Letra grande en toda la app. Por defecto, tamaño normal.
  late bool _largeText =
      (widget.args.initialPersonalization?[largeTextKey] as bool?) ?? false;

  // Recordatorios / pantalla de inicio. Por defecto, activado.
  late bool _reminders =
      (widget.args.initialPersonalization?[remindersKey] as bool?) ?? true;

  // Tema elegido inicialmente. Se ajusta si cambia el modo de contraste alto.
  late String _themeId =
      (widget.args.initialPersonalization?[themeKey] as String?) ??
      defaultAppTheme.id;

  bool _confettiBlocked(BuildContext context, {bool listen = false}) {
    if (widget.args.lessStimuli != null) return widget.args.lessStimuli!;
    final session = listen ? context.watch<Session>() : context.read<Session>();
    return !session.isStaff && session.lessStimuli;
  }

  bool _effectiveHighContrast(BuildContext context, {bool listen = false}) {
    if (widget.args.highContrast != null) return widget.args.highContrast!;
    final session = listen ? context.watch<Session>() : context.read<Session>();
    return !session.isStaff && session.highContrast;
  }

  // endregion

  // region Envío

  // Ejecuta lo que pida quien abrió el flujo (crear el alumno o guardar el
  // cambio de rol) y cierra avisando de que se ha guardado.
  Future<void> _confirm() async {
    final confettiValue = _confettiBlocked(context) ? false : _confetti;
    final highContrast = _effectiveHighContrast(context);
    final resolvedThemeId = themeById(_themeId, highContrast: highContrast).id;

    setState(() {
      _saving = true;
      _error = null;
    });

    final session = context.read<Session>();

    try {
      await widget.args.onConfirm({
        confettiKey: confettiValue,
        largeTextKey: _largeText,
        themeKey: resolvedThemeId,
        remindersKey: _reminders,
      });
      if (!mounted) return;
      if (widget.embedded) {
        // En la pestaña de ajustes no hay pantalla a la que volver: se avisa
        // de que se ha guardado y se queda aquí.
        _showSaved();
      } else {
        context.pop(true);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Aviso de "guardado" abajo (verde; el lector de pantalla lo anuncia).
  void _showSaved() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          duration: const Duration(seconds: 4),
          content: Semantics(
            liveRegion: true,
            child: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: Colors.white),
                SizedBox(width: 12),
                Expanded(child: Text('Cambios guardados.')),
              ],
            ),
          ),
        ),
      );
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blockConfetti = _confettiBlocked(context, listen: true);
    final effectiveConfetti = blockConfetti ? false : _confetti;
    final highContrast = _effectiveHighContrast(context, listen: true);
    final availableThemes = themesForMode(highContrast: highContrast);
    final selectedTheme = themeById(_themeId, highContrast: highContrast);

    return Scaffold(
      // Dentro de la pestaña de ajustes, la barra superior es la del marco.
      appBar: widget.embedded
          ? null
          : AppBar(
              leadingWidth: AppBackButton.width,
              leading: AppBackButton(
                onPressed: _saving ? null : () => context.pop(),
              ),
              title: const Text('Opciones de personalización'),
            ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            // En la pestaña de ajustes del alumno no hay scroll: se ve una
            // opción cada vez, con flechas para pasar de una a otra.
            child: widget.embedded
                ? _buildPager(
                    blockConfetti: blockConfetti,
                    effectiveConfetti: effectiveConfetti,
                    availableThemes: availableThemes,
                    selectedTheme: selectedTheme,
                    highContrast: highContrast,
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.embedded)
                          // TODO: confirmar este título con el grupo (no hay
                          // prototipo de la pestaña de ajustes).
                          Semantics(
                            header: true,
                            child: Text(
                              'Mi personalización',
                              style: theme.textTheme.headlineMedium,
                            ),
                          )
                        else
                          Text(
                            'Personalización de ${widget.args.username}.',
                            style: theme.textTheme.bodyLarge,
                          ),
                        const SizedBox(height: 24),

                        // Una fila por opción: nombre y control al lado, más su
                        // descripción debajo. Bajo el tamaño de letra y el tema, una
                        // vista previa.
                        for (final option in personalizationOptions) ...[
                          _buildOption(
                            option,
                            blockConfetti: blockConfetti,
                            effectiveConfetti: effectiveConfetti,
                            availableThemes: availableThemes,
                            selectedThemeId: selectedTheme.id,
                          ),
                          if (option.key == largeTextKey) _buildTextPreview(),
                          if (option.key == themeKey)
                            _buildThemePreview(
                              selectedTheme,
                              highContrast: highContrast,
                            ),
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

  // region Pase de opciones (modo embedded)

  // Pestaña de ajustes del alumno, sin scroll: se ve una opción cada vez, con
  // flechas para ir a la anterior y a la siguiente, y el botón de guardar
  // siempre debajo. Si una opción no cupiera en la pantalla (por ejemplo, con
  // letra grande), se reduce un poco en lugar de hacer scroll.
  Widget _buildPager({
    required bool blockConfetti,
    required bool effectiveConfetti,
    required List<AppThemeOption> availableThemes,
    required AppThemeOption selectedTheme,
    required bool highContrast,
  }) {
    final theme = Theme.of(context);
    final options = personalizationOptions;
    final option = options[_page];
    final isFirst = _page == 0;
    final isLast = _page == options.length - 1;

    // Botones de flecha grandes (64 px).
    final arrowStyle = IconButton.styleFrom(minimumSize: const Size(64, 64));

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // TODO: confirmar este título con el grupo (no hay prototipo de la
          // pestaña de ajustes).
          Semantics(
            header: true,
            child: Text(
              'Mi personalización',
              style: theme.textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 16),

          // La opción actual ocupa el espacio que queda, centrada.
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: constraints.maxWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildOption(
                          option,
                          blockConfetti: blockConfetti,
                          effectiveConfetti: effectiveConfetti,
                          availableThemes: availableThemes,
                          selectedThemeId: selectedTheme.id,
                        ),
                        if (option.key == largeTextKey) _buildTextPreview(),
                        if (option.key == themeKey)
                          _buildThemePreview(
                            selectedTheme,
                            highContrast: highContrast,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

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

          // Flechas y "2 de 4".
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(
                tooltip: 'Opción anterior',
                style: arrowStyle,
                onPressed: (isFirst || _saving)
                    ? null
                    : () => setState(() => _page--),
                icon: const Icon(Icons.arrow_back, size: 32),
              ),
              const SizedBox(width: 24),
              Semantics(
                liveRegion: true,
                label: '${option.label}, ${_page + 1} de ${options.length}',
                excludeSemantics: true,
                child: Text(
                  '${_page + 1} de ${options.length}',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 24),
              IconButton.filledTonal(
                tooltip: 'Opción siguiente',
                style: arrowStyle,
                onPressed: (isLast || _saving)
                    ? null
                    : () => setState(() => _page++),
                icon: const Icon(Icons.arrow_forward, size: 32),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildButtons(),
        ],
      ),
    );
  }

  // endregion

  // Una opción: su nombre a la izquierda, el control a la derecha y su
  // descripción debajo.
  Widget _buildOption(
    AccessibilityOption option, {
    required bool blockConfetti,
    required bool effectiveConfetti,
    required List<AppThemeOption> availableThemes,
    required String selectedThemeId,
  }) {
    final theme = Theme.of(context);
    final Widget control = switch (option.key) {
      confettiKey => _buildSwitch(
        label: option.label,
        value: effectiveConfetti,
        onText: 'Activado',
        offText: 'Desactivado',
        disabled: blockConfetti,
        onChanged: (v) => setState(() => _confetti = v),
      ),
      largeTextKey => _buildSwitch(
        label: option.label,
        value: _largeText,
        onText: 'Grande',
        offText: 'Normal',
        onChanged: (v) => setState(() => _largeText = v),
      ),
      themeKey => _buildThemeDropdown(
        option.label,
        availableThemes: availableThemes,
        selectedThemeId: selectedThemeId,
      ),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 2,
                child: Text(option.label, style: theme.textTheme.titleMedium),
              ),
              const SizedBox(width: 16),
              Expanded(flex: 3, child: control),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            option.description,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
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
    bool disabled = false,
  }) {
    final theme = Theme.of(context);

    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: label,
            child: Switch(
              value: value,
              onChanged: (_saving || disabled) ? null : onChanged,
            ),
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
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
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

  // Desplegable con los temas disponibles según contraste_alto. Cada uno lleva
  // delante un círculo de su color.
  Widget _buildThemeDropdown(
    String label, {
    required List<AppThemeOption> availableThemes,
    required String selectedThemeId,
  }) {
    return Semantics(
      label: label,
      child: DropdownButtonFormField<String>(
        value: selectedThemeId,
        isExpanded: true,
        items: [
          for (final t in availableThemes)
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
  Widget _buildThemePreview(
    AppThemeOption option, {
    required bool highContrast,
  }) {
    final scheme = schemeForTheme(option, highContrast: highContrast);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ExcludeSemantics(
        child: Theme(
          data: Theme.of(context).copyWith(colorScheme: scheme),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: highContrast ? scheme.surface : scheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
              border: highContrast
                  ? Border.all(color: scheme.outline, width: 2)
                  : null,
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
                    color: highContrast
                        ? scheme.onSurface
                        : scheme.onPrimaryContainer,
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
      mainAxisAlignment: widget.embedded
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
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
        // "Atrás" no tiene sentido dentro de la pestaña de ajustes.
        if (!widget.embedded) ...[
          const SizedBox(width: 12),
          TextButton(
            onPressed: _saving ? null : () => context.pop(),
            style: TextButton.styleFrom(minimumSize: const Size(0, 56)),
            child: const Text('Atrás'),
          ),
        ],
      ],
    );
  }

  // endregion
}
