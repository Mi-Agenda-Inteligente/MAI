import 'package:flutter/material.dart';

// Botón de "Volver" para la esquina superior izquierda del AppBar. Es grande,
// de un rojo pastel y se pone rojo chillón al pasar el ratón por encima, al
// pulsarlo o al llegar a él con el teclado.
class AppBackButton extends StatelessWidget {
  // Ancho que debe reservar el AppBar para este botón (leadingWidth).
  static const double width = 88;

  // Qué hacer al pulsarlo. Si es null, el botón se ve desactivado.
  final VoidCallback? onPressed;

  const AppBackButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    // Rojo pastel (reposo) y rojo chillón (hover / pulsado / foco).
    const pastelRed = Color(0xFFFFCDD2);
    const pastelRedBorder = Color(0xFFEF9A9A);
    const vividRed = Color(0xFFFF1744);
    const darkRed = Color(0xFFB71C1C);

    bool isHot(Set<WidgetState> states) =>
        states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed) ||
            states.contains(WidgetState.focused);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: IconButton(
        tooltip: 'Volver',
        iconSize: 36,
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_back_rounded),
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(64, 64)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
          // Fondo: rojo pastel en reposo, rojo chillón en hover/pulsado/foco.
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return scheme.surfaceContainerHighest;
            }
            return isHot(states) ? vividRed : pastelRed;
          }),
          // Icono: rojo oscuro sobre el pastel y blanco sobre el rojo chillón.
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
        ),
      ),
    );
  }
}