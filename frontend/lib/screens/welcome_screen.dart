import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/mascot.dart';

/// Pantalla de bienvenida que sale al iniciar sesión. La mascota saluda sola
/// y el botón de debajo lleva a la pantalla de siempre.
class WelcomeScreen extends StatelessWidget {
  /// Crea la pantalla de bienvenida.
  const WelcomeScreen({super.key});

  /// Ruta a la que se va al continuar. Sin recordatorios, el router la
  /// cambia por /agenda.
  static const homeRoute = '/home';

  void _continue(BuildContext context) => context.go(homeRoute);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    // El gesto de volver también continúa.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _continue(context);
      },
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) {
              // Mascota grande, dejando sitio para el título y el botón.
              final size = (c.maxHeight * 0.38).clamp(160.0, 320.0).toDouble();
              final width = size < c.maxWidth - 96 ? size : c.maxWidth - 96;

              // Rectángulo pálido que rodea título, mascota y botón, con el
              // color de la paleta elegida. Sin scroll: si no cabe, se reduce.
              final boxWidth = c.maxWidth - 32 < 560 ? c.maxWidth - 32 : 560.0;

              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Container(
                    width: boxWidth,
                    margin: const EdgeInsets.symmetric(vertical: 16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          header: true,
                          liveRegion: true,
                          child: Text(
                            '¡Bienvenido a tu agenda!',
                            style: text.displaySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Pet(
                          size: width,
                          animation: Pet.greeting,
                          autoPlay: true,
                          semanticLabel: 'Mascota saludando. Pulsa para que vuelva a saludar',
                        ),
                        const SizedBox(height: 12),

                        // Botón grande, a todo el ancho (con un máximo).
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: scheme.primary,
                                foregroundColor: scheme.onPrimary,
                                minimumSize: const Size.fromHeight(80),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 20,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                textStyle: text.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onPressed: () => _continue(context),
                              child: const Text(
                                'Continuar a tus tareas',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}