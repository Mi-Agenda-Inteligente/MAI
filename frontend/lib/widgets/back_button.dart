import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/session.dart';
import 'task_pictos.dart';
import 'ui_pictos.dart';

/// Botón de "Volver" para la esquina superior izquierda del AppBar. Es
/// de un rojo pastel y se pone rojo chillón al pasar el ratón por encima, al
/// pulsarlo o al llegar a él con el teclado.
/// Por defecto lleva la flecha y el texto "Volver" (pensado para los alumnos).
/// Si el alumno tiene pictogramas activados, junto a la flecha sale el
/// pictograma de "volver" (ver ui_pictos.dart).
/// Con `showLabel: false` queda solo la flecha, más minimalista (pensado para
/// los tutores); en ese caso hay que reservar `iconOnlyWidth` en el AppBar.
class AppBackButton extends StatelessWidget {
  /// Ancho que debe reservar el AppBar para el botón con texto (leadingWidth).
  static const double width = 192;

  /// Ancho que debe reservar el AppBar para el botón de solo icono
  /// (`showLabel: false`).
  static const double iconOnlyWidth = 76;

  /// Qué hacer al pulsarlo. Si es null, el botón se ve desactivado.
  final VoidCallback? onPressed;

  /// true = flecha y texto "Volver"; false = solo la flecha.
  final bool showLabel;

  /// Crea el botón de volver con la etiqueta y acción indicadas.
  const AppBackButton({
    super.key,
    required this.onPressed,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showPictos = context.watch<Session>().showPictograms;

    // Rojo pastel (reposo) y rojo chillón (hover / pulsado / foco).
    const pastelRed = Color(0xFFFFCDD2);
    const pastelRedBorder = Color(0xFFEF9A9A);
    const vividRed = Color(0xFFFF1744);
    const darkRed = Color(0xFFB71C1C);

    bool isHot(Set<WidgetState> states) =>
        states.contains(WidgetState.hovered) ||
        states.contains(WidgetState.pressed) ||
        states.contains(WidgetState.focused);

    // Estilo común a las dos versiones (con y sin texto).
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      // Fondo: rojo pastel en reposo, rojo chillón en hover/pulsado/foco.
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return scheme.surfaceContainerHighest;
        }
        return isHot(states) ? vividRed : pastelRed;
      }),
      // Icono y texto: rojo oscuro sobre el pastel y blanco sobre el rojo
      // chillón.
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return scheme.onSurface.withAlpha(97);
        }
        return isHot(states) ? Colors.white : darkRed;
      }),
      // Borde: refuerza que se vea como botón.
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return null;
        return BorderSide(
          color: isHot(states) ? vividRed : pastelRedBorder,
          width: 2.5,
        );
      }),
    );

    // Margen exterior para separarlo de la esquina superior izquierda.
    const outerPadding = EdgeInsets.only(
      left: 20,
      right: 8,
      top: 14,
      bottom: 2,
    );

    // Solo icono.
    if (!showLabel) {
      return Padding(
        padding: outerPadding,
        child: IconButton(
          tooltip: 'Volver',
          iconSize: 24,
          onPressed: onPressed,
          icon: const Icon(Icons.arrow_back_rounded),
          style: style,
        ),
      );
    }

    // Icono y texto. FittedBox encoge el botón si no cabe en el espacio que
    // reserva el AppBar (por ejemplo, con la letra grande), en vez de
    // desbordar.
    return Padding(
      padding: outerPadding,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: onPressed,
          style: style.copyWith(
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 14),
            ),
            textStyle: WidgetStatePropertyAll(
              Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          // Flecha, pictograma (si los tiene activados) y texto.
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.arrow_back_rounded, size: 24),
              if (showPictos) ...[
                const SizedBox(width: 6),
                const TaskPictoImage(UiPictos.back, size: 24),
              ],
              const SizedBox(width: 6),
              const Text('Volver'),
            ],
          ),
        ),
      ),
    );
  }
}
