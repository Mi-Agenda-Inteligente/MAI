import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

// Avisos para marcar una tarea como hecha desde la vista del alumno (HU-23):
//   1) "¿Has terminado esta tarea?"  ->  [Confirmar ✓]  [Volver]
//   2) "¡Bien hecho!" con confeti.
// Los avisos salen con un fundido y el resto de la pantalla se oscurece para
// dar énfasis al cuadro. Si las animaciones están desactivadas en los ajustes
// (ThemeController), no hay fundido ni confeti.

/// Verde de "terminado" (el del boceto). Con texto negro tiene un contraste alto.
const completedGreen = Color(0xFF6DBE2B);

// region Pregunta de confirmar

/// Pregunta si la tarea está terminada. Devuelve true solo si se pulsa
/// "Confirmar"; con "Volver", tocando fuera del cuadro o con Escape devuelve
/// false y no hay que marcar nada.
Future<bool> askStudentToComplete(BuildContext context) async {
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar',
    barrierColor: Colors.black54,
    transitionDuration: _fadeDuration(context),
    transitionBuilder: _fade,
    pageBuilder: (_, _, _) => const _AskPanel(),
  );
  return result == true;
}

// endregion

// region Felicitación

/// Cuadro de "¡Bien hecho!" con confeti. Se cierra solo a los 4 segundos o al
/// tocar en cualquier sitio. Con `confetti: false` (opción de personalización
/// del alumno, desactivada por defecto) sale solo el cuadro, sin confeti.
/// TODO: el boceto también prevé personajes elegidos por el niño; de momento
///  solo hay confeti.
Future<void> showCelebration(BuildContext context, {bool confetti = false}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar',
    barrierColor: Colors.black.withAlpha(150),
    transitionDuration: _fadeDuration(context),
    transitionBuilder: _fade,
    pageBuilder: (_, _, _) => _CelebrationPanel(confetti: confetti),
  );
}

// endregion

// region Aviso verde de "Tareas completadas"

/// Etiqueta verde que se muestra cuando están hechas todas las tareas.
class CompletedBadge extends StatelessWidget {
  /// Crea la etiqueta de tareas completadas.
  const CompletedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Semantics(
      liveRegion: true, // los lectores de pantalla lo anuncian al aparecer
      label: 'Tareas completadas',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: completedGreen,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Tareas completadas',
                style: text.titleLarge?.copyWith(color: Colors.black),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.check, size: 32, color: Colors.black),
            ],
          ),
        ),
      ),
    );
  }
}

// endregion

// region Piezas comunes

// Duración del fundido: ninguna si las animaciones están desactivadas.
Duration _fadeDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 300);

// Fundido de entrada de los cuadros.
Widget _fade(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondary,
  Widget child,
) {
  return FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  );
}

// Cuadro grande y redondeado: ocupa buena parte de la pantalla y centra lo
// que lleva dentro.
class _BigPanel extends StatelessWidget {
  final Widget child;

  const _BigPanel({required this.child});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Ancho: hasta 560 px, o toda la pantalla menos los márgenes.
    final width = math.min(560.0, size.width - 48);

    return SafeArea(
      child: Center(
        child: Material(
          // Mismo fondo que el resto de avisos.
          color:
              Theme.of(context).dialogTheme.backgroundColor ??
              Theme.of(context).colorScheme.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(40),
          ),
          child: ConstrainedBox(
            // Altura mínima: la mitad de la pantalla.
            constraints: BoxConstraints(minHeight: size.height * 0.5),
            child: SizedBox(
              width: width,
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Center(child: SingleChildScrollView(child: child)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// endregion

// region Cuadro de la pregunta

class _AskPanel extends StatelessWidget {
  const _AskPanel();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    // Mismo estilo que el aviso de descartar.
    final base = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(64),
      textStyle: text.titleLarge,
    );
    final width = math.min(440.0, MediaQuery.sizeOf(context).width - 48);
    final scheme = Theme.of(context).colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(40)),
      // Sin scroll: si no cabe, se reduce.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Los lectores de pantalla lo anuncian al abrirse.
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(
                    '¿Has terminado esta tarea?',
                    textAlign: TextAlign.center,
                    style: text.headlineLarge,
                  ),
                ),
                const SizedBox(height: 28),
                // Confirmar: verde, con el check detrás del texto.
                FilledButton.icon(
                  style: base.merge(
                    FilledButton.styleFrom(
                      backgroundColor: completedGreen,
                      foregroundColor: Colors.black,
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.check, size: 28),
                  label: const Text('Confirmar'),
                ),
                const SizedBox(height: 16),
                // Volver: más claro que Confirmar, pero con color y borde
                // para que se vean sus límites.
                FilledButton.tonal(
                  style: base.merge(
                    FilledButton.styleFrom(
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
                      side: BorderSide(color: scheme.primary, width: 2),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Volver'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// endregion

// region Cuadro de la felicitación

class _CelebrationPanel extends StatefulWidget {
  // false = sin confeti (el alumno lo tiene desactivado, que es lo normal).
  final bool confetti;

  const _CelebrationPanel({required this.confetti});

  @override
  State<_CelebrationPanel> createState() => _CelebrationPanelState();
}

class _CelebrationPanelState extends State<_CelebrationPanel> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Se cierra solo pasados unos segundos.
    _timer = Timer(const Duration(seconds: 4), () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return GestureDetector(
      // Tocar en cualquier sitio lo cierra.
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).pop(),
      child: Stack(
        children: [
          _BigPanel(
            child: Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                '¡Bien hecho!',
                textAlign: TextAlign.center,
                style: text.displayMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          // Confeti por encima, sin interferir con los toques. Si el alumno lo
          // tiene desactivado, o las animaciones están desactivadas, no hay.
          if (widget.confetti && !reduceMotion)
            const Positioned.fill(child: IgnorePointer(child: _Confetti())),
        ],
      ),
    );
  }
}

// endregion

// region Confeti

// Un trozo de confeti: dónde empieza y cómo cae.
class _Piece {
  final double x; // Posición horizontal (0 a 1 del ancho).
  final double delay; // Cuándo empieza a caer (fracción de la animación).
  final double speed; // Velocidad de caída.
  final double sway; // Cuánto se balancea de lado a lado (px).
  final double phase; // Fase del balanceo.
  final double size;
  final double spin; // Cuánto gira.
  final Color color;
  final bool round;

  const _Piece({
    required this.x,
    required this.delay,
    required this.speed,
    required this.sway,
    required this.phase,
    required this.size,
    required this.spin,
    required this.color,
    required this.round,
  });
}

class _Confetti extends StatefulWidget {
  const _Confetti();

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti>
    with SingleTickerProviderStateMixin {
  // La animación dura lo mismo que el cuadro, para que acabe a la vez.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  )..forward();

  static const _colors = [
    Color(0xFFEF5350),
    Color(0xFFFFD54F),
    Color(0xFF42A5F5),
    Color(0xFF66BB6A),
    Color(0xFFAB47BC),
    Color(0xFFFFA726),
  ];

  late final List<_Piece> _pieces = _makePieces();

  List<_Piece> _makePieces() {
    final random = math.Random();
    return List.generate(90, (_) {
      return _Piece(
        x: random.nextDouble(),
        delay: random.nextDouble() * 0.4,
        speed: 0.8 + random.nextDouble() * 0.6,
        sway: 10 + random.nextDouble() * 30,
        phase: random.nextDouble() * math.pi * 2,
        size: 8 + random.nextDouble() * 8,
        spin: random.nextDouble() * 10 - 5,
        color: _colors[random.nextInt(_colors.length)],
        round: random.nextBool(),
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        painter: _ConfettiPainter(_pieces, _controller.value),
        size: Size.infinite,
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;

  // Cuánto lleva la animación (0 a 1).
  final double progress;

  _ConfettiPainter(this.pieces, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in pieces) {
      // Avance de este trozo, teniendo en cuenta cuándo empieza.
      final t = ((progress - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1) continue;

      final y = -20 + t * p.speed * (size.height + 40);
      final x = p.x * size.width + math.sin(t * 6 + p.phase) * p.sway;

      // Se desvanece al final de su caída.
      final alpha = t > 0.85 ? (1 - t) / 0.15 : 1.0;
      final paint = Paint()
        ..color = p.color.withValues(alpha: alpha.clamp(0.0, 1.0));

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * t * 2);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.size,
            height: p.size * 0.6,
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}

// endregion