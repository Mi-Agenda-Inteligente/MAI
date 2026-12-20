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
              final size = (c.maxHeight * 0.45).clamp(160.0, 380.0).toDouble();
              final width = size < c.maxWidth - 64 ? size : c.maxWidth - 64;

              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        header: true,
                        liveRegion: true,
                        child: Text(
                          'Bienvenido a tu agenda',
                          style: text.displaySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 32),
                      Pet(
                        size: width,
                        animation: Pet.greeting,
                        autoPlay: true,
                        semanticLabel: 'Mascota saludando. Pulsa para que vuelva a saludar',
                      ),
                      const SizedBox(height: 32),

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
              );
            },
          ),
        ),
      ),
    );
  }
}
