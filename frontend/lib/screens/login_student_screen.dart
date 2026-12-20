import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/mascot.dart';

// Colores de esta pantalla (locales, sin tocar la carpeta theme/).
// Azul petróleo: apto para daltonismo y con mucho contraste con el blanco.
const _petrol = Color(0xFF004D5E);
const _petrolDark = Color(0xFF003845);
// Amarillo suave: con texto marrón oscuro tiene contraste alto.
const _yellow = Color(0xFFFFE9A6);
const _yellowStrong = Color(0xFFFFC83D);
const _yellowBorder = Color(0xFFE5B93C);
const _onYellow = Color(0xFF3B2F00);
// Fondo muy suave con un toque azulado.
const _background = Color(0xFFF4F9FA);

/// Pantalla de bienvenida que permite al alumno elegir cómo iniciar sesión.
class LoginStudentScreen extends StatelessWidget {
  /// Crea la pantalla de acceso para alumnos.
  const LoginStudentScreen({super.key});

  // Ancho máximo del bloque de tarjetas y margen del Padding de la pantalla.
  static const _contentMaxWidth = 800.0;
  static const _pagePadding = 24.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, screen) {
            // Hueco libre a cada lado del bloque centrado de tarjetas.
            final sideSpace =
                (screen.maxWidth - _contentMaxWidth) / 2 - _pagePadding;
            // Si hay sitio, la mascota va en la esquina de la ventana, grande.
            final roomy = sideSpace >= 120;
            final cornerSize = (sideSpace - 8).clamp(120.0, 240.0);

            return Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(_pagePadding),
                  child: Column(
                    children: [
                      // Pantalla estrecha: la mascota ocupa su propia fila.
                      if (!roomy) ...[
                        const Align(
                          alignment: Alignment.centerRight,
                          child: Pet(size: 110),
                        ),
                        const SizedBox(height: 8),
                      ],
                      Semantics(
                        header: true,
                        child: Text(
                          '¡Hola! ¿Quién eres?',
                          style: text.displaySmall?.copyWith(
                            color: _petrol,
                            fontWeight: FontWeight.w700,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final wide =
                                constraints.maxWidth > constraints.maxHeight;

                            final cards = [
                              _OptionCard(
                                icon: Icons.keyboard,
                                label: 'Con mi usuario',
                                background: _petrol,
                                border: _petrolDark,
                                foreground: Colors.white,
                                iconCircle: Colors.white.withAlpha(45),
                                onTap: () => context.go('/login/username'),
                              ),
                              _OptionCard(
                                icon: Icons.image,
                                label: 'Con pictogramas',
                                background: _yellow,
                                border: _yellowBorder,
                                foreground: _onYellow,
                                iconCircle: _yellowStrong,
                                onTap: () => context.go('/login/pictograms'),
                              ),
                            ];

                            // Pantalla ancha: una al lado de otra. Alta: una
                            // encima de otra. En ambos casos se reparten el
                            // espacio, sin scroll.
                            return Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: _contentMaxWidth,
                                ),
                                child: wide
                                    ? Row(
                                        children: [
                                          Expanded(child: cards[0]),
                                          const SizedBox(width: 24),
                                          Expanded(child: cards[1]),
                                        ],
                                      )
                                    : Column(
                                        children: [
                                          Expanded(child: cards[0]),
                                          const SizedBox(height: 24),
                                          Expanded(child: cards[1]),
                                        ],
                                      ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                // Mascota grande en la esquina superior derecha de la ventana.
                if (roomy)
                  Positioned(top: 8, right: 16, child: Pet(size: cornerSize)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color background;
  final Color border;
  final Color foreground;
  final Color iconCircle;
  final VoidCallback onTap;

  const _OptionCard({
    required this.icon,
    required this.label,
    required this.background,
    required this.border,
    required this.foreground,
    required this.iconCircle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const radius = 32.0;

    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      // La sombra va fuera del Material para que no la recorte.
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(40),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
            side: BorderSide(color: border, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            splashColor: foreground.withAlpha(50),
            highlightColor: foreground.withAlpha(25),
            child: Center(
              // FittedBox reduce el contenido si no cabe, en vez de desbordar.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Círculo de color detrás del icono.
                      Container(
                        padding: const EdgeInsets.all(28),
                        decoration: BoxDecoration(
                          color: iconCircle,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 72, color: foreground),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        label,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: foreground,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
