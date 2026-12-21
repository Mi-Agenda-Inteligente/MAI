import 'dart:async';

import 'package:flutter/material.dart';

/// Enseña un aviso temporal abajo, con el mismo aspecto que el resto de la
/// app: fondo pastel, contorno fino y esquinas redondeadas. Aparece y se
/// desvanece con un fundido, en lugar de salir y desaparecer de golpe (salvo
/// que el usuario tenga las animaciones reducidas).
///
/// Con [isError] usa los colores de error (por ejemplo, "Actividad
/// eliminada"); si no, los neutros de la app.
void showAppNotice(
  BuildContext context, {
  required String message,
  IconData icon = Icons.info_outline_rounded,
  bool isError = false,
  Duration duration = const Duration(seconds: 4),
}) {
  final scheme = Theme.of(context).colorScheme;
  final text = Theme.of(context).textTheme;

  final background = isError
      ? scheme.errorContainer
      : scheme.secondaryContainer;
  final foreground = isError
      ? scheme.onErrorContainer
      : scheme.onSecondaryContainer;
  final border = isError ? scheme.error : scheme.outlineVariant;

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        // El recuadro lo dibuja el aviso (para poder desvanecerlo entero): la
        // barra de Material queda transparente y sin sombra.
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        duration: duration,
        content: _FadingNotice(
          visibleFor: duration,
          child: Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(20),
                // Contorno fino, como las tarjetas de la app.
                border: Border.all(color: border, width: 1.5),
              ),
              child: Row(
                children: [
                  Icon(icon, color: foreground, size: 32),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      message,
                      style: text.titleLarge?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
}

// Aparece con un fundido, se deja ver entero y, justo antes de que Material lo
// cierre, se desvanece poco a poco.
class _FadingNotice extends StatefulWidget {
  final Duration visibleFor;
  final Widget child;

  const _FadingNotice({required this.visibleFor, required this.child});

  @override
  State<_FadingNotice> createState() => _FadingNoticeState();
}

class _FadingNoticeState extends State<_FadingNotice>
    with TickerProviderStateMixin {
  static const _fadeIn = Duration(milliseconds: 350);
  static const _fadeOut = Duration(milliseconds: 600);

  late final AnimationController _inController = AnimationController(
    vsync: this,
    duration: _fadeIn,
  );
  late final AnimationController _outController = AnimationController(
    vsync: this,
    duration: _fadeOut,
  );
  late final Animation<double> _in = CurvedAnimation(
    parent: _inController,
    curve: Curves.easeOut,
  );
  late final Animation<double> _out = CurvedAnimation(
    parent: _outController,
    curve: Curves.easeIn,
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Entrada: de transparente a visible.
    _inController.forward();
    // Salida: el fundido termina cuando Material cierra el aviso.
    final wait = widget.visibleFor - _fadeOut;
    _timer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (mounted) _outController.forward();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _inController.dispose();
    _outController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Con las animaciones reducidas no hay fundido.
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;

    return AnimatedBuilder(
      animation: Listenable.merge([_in, _out]),
      builder: (context, child) =>
          Opacity(opacity: _in.value * (1 - _out.value), child: child),
      child: widget.child,
    );
  }
}