import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/session.dart';
import 'task_pictos.dart';
import 'ui_pictos.dart';

/// Botón de "Salir" para la esquina superior derecha del AppBar.
/// Misma geometría, borde y padding que AppBackButton, pero con fondo blanco
/// recubierto y borde marcado.
/// Con `showPicto: true` (alumnos) muestra el pictograma de salir si los tiene
/// activados; con `showPicto: false` (tutores/admin) muestra solo el icono y texto.
class AppLogoutButton extends StatelessWidget {
  /// Acción que se ejecuta al pulsar el botón.
  final VoidCallback? onPressed;
  /// Indica si debe mostrarse el pictograma de salir cuando el alumno los tiene activados.
  final bool showPicto;

  /// Crea el botón de salir con la acción indicada.
  const AppLogoutButton({
    super.key,
    required this.onPressed,
    this.showPicto = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showPictos = showPicto && context.watch<Session>().showPictograms;

    bool isHot(Set<WidgetState> states) =>
        states.contains(WidgetState.hovered) ||
        states.contains(WidgetState.pressed) ||
        states.contains(WidgetState.focused);

    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 14),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      // Fondo blanco en reposo y ligeramente tintado al pasar el ratón o enfocar.
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return scheme.surfaceContainerHighest;
        }
        return isHot(states) ? scheme.surfaceContainerLow : Colors.white;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return scheme.onSurface.withAlpha(97);
        }
        return scheme.onSurface;
      }),
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return null;
        return BorderSide(
          color: isHot(states) ? scheme.primary : scheme.outline,
          width: 2.5,
        );
      }),
      textStyle: WidgetStatePropertyAll(
        Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    );

    // Mismo margen superior que AppBackButton para quedar alineado en el AppBar.
    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 20, top: 14, bottom: 2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: onPressed,
          style: style,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.logout_rounded, size: 24),
              if (showPictos) ...[
                const SizedBox(width: 6),
                const TaskPictoImage(UiPictos.exit, size: 24),
              ],
              const SizedBox(width: 6),
              const Text('Salir'),
            ],
          ),
        ),
      ),
    );
  }
}
