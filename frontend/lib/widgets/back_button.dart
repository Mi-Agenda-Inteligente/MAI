import 'package:flutter/material.dart';

// Botón de "Volver" para la esquina superior izquierda del AppBar. Se ve
// claramente como botón (caja con borde) y se pone rojo al pasar el ratón
// por encima, al pulsarlo o al llegar a él con el teclado.
class AppBackButton extends StatelessWidget {
  // Ancho que debe reservar el AppBar para este botón (leadingWidth).
  static const double width = 72;

  // Qué hacer al pulsarlo. Si es null, el botón se ve desactivado.
  final VoidCallback? onPressed;

  const AppBackButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Rojo oscuro: el icono blanco encima tiene un contraste de unos 5,6:1.
    const red = Color(0xFFC62828);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: IconButton(
        tooltip: 'Volver',
        iconSize: 28,
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_back_rounded),
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          // Fondo: pastel normal y rojo si el ratón está encima, se pulsa o
          // tiene el foco del teclado.
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return scheme.surfaceContainerHighest;
            }
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.pressed) ||
                states.contains(WidgetState.focused)) {
              return red;
            }
            return scheme.primaryContainer;
          }),
          // Icono: blanco sobre el rojo y del color principal el resto del tiempo.
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return scheme.onSurface.withAlpha(97);
            }
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.pressed) ||
                states.contains(WidgetState.focused)) {
              return Colors.white;
            }
            return scheme.primary;
          }),
          // Borde: es lo que hace que se note que es un botón.
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return null;
            final hot = states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.pressed) ||
                states.contains(WidgetState.focused);
            return BorderSide(color: hot ? red : scheme.primary, width: 2);
          }),
        ),
      ),
    );
  }
}