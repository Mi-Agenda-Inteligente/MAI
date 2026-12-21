import 'package:flutter/material.dart';

// Avisos para descartar (quitar) una tarea desde la vista del alumno.
// Son dos pantallas grandes, una detrás de otra:
//   1) "¿Descartamos esta tarea?"  ->  [Descartar]  [Volver]
//   2) "Ok, vamos a quitarla."     ->  [Confirmar]
// Para los alumnos no se dice "cancelar" ni "eliminar", sino "descartar".

// region Flujo completo

/// Pregunta si se descarta la tarea y, si se elige "Descartar", pide la
/// confirmación. Devuelve true solo si se llega hasta "Confirmar"; en
/// cualquier otro caso (Volver, tocar fuera del aviso...) devuelve false y no
/// hay que borrar nada.
Future<bool> askStudentToDiscard(BuildContext context) async {
  // Primer aviso. "Descartar" va más oscuro para que destaque sobre "Volver".
  final discard = await showDialog<bool>(
    context: context,
    builder: (_) => const _BigDialog(
      title: '¿Descartamos esta tarea?',
      buttons: [
        _DialogButton(label: 'Descartar', value: true, dark: true),
        _DialogButton(label: 'Volver', value: false),
      ],
    ),
  );
  if (discard != true || !context.mounted) return false;

  // Segundo aviso.
  // TODO: este botón es un placeholder para la funcionalidad de planes B;
  //  de momento solo confirma que se quita la tarea.
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => const _BigDialog(
      title: 'Ok, vamos a quitarla.',
      buttons: [_DialogButton(label: 'Confirmar', value: true, dark: true)],
    ),
  );
  return confirmed == true;
}

// endregion

// region Piezas del aviso

// Un botón del aviso: su texto, lo que devuelve al pulsarlo y si va oscuro.
class _DialogButton {
  final String label;
  final bool value;
  final bool dark;

  const _DialogButton({
    required this.label,
    required this.value,
    this.dark = false,
  });
}

// Aviso grande y redondeado: título centrado y botones a lo ancho, uno
// debajo de otro.
class _BigDialog extends StatelessWidget {
  final String title;
  final List<_DialogButton> buttons;

  const _BigDialog({required this.title, required this.buttons});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    // Botones grandes (64 px de alto) con texto grande.
    final buttonStyle = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(64),
      textStyle: text.titleLarge,
    );

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(40)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Los lectores de pantalla lo anuncian al abrirse.
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: text.headlineLarge,
                ),
              ),
              const SizedBox(height: 28),
              for (var i = 0; i < buttons.length; i++) ...[
                if (i > 0) const SizedBox(height: 16),
                buttons[i].dark
                    ? FilledButton(
                        style: buttonStyle,
                        onPressed: () =>
                            Navigator.of(context).pop(buttons[i].value),
                        child: Text(buttons[i].label),
                      )
                    // Botón más claro, con color y borde para que se vean
                    // sus límites.
                    : FilledButton.tonal(
                        style: buttonStyle.merge(
                          FilledButton.styleFrom(
                            backgroundColor: scheme.primaryContainer,
                            foregroundColor: scheme.onPrimaryContainer,
                            side: BorderSide(color: scheme.primary, width: 2),
                          ),
                        ),
                        onPressed: () =>
                            Navigator.of(context).pop(buttons[i].value),
                        child: Text(buttons[i].label),
                      ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// endregion