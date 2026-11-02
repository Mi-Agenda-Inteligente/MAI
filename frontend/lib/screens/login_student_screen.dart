import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class LoginStudentScreen extends StatelessWidget {
  const LoginStudentScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => context.go('/login/staff'),
                  child: const Text('No soy un alumno'),
                ),
              ),
              const SizedBox(height: 8),
              Semantics(
                header: true,
                child: Text(
                  '¡Hola! ¿Quién eres?',
                  style: text.displaySmall,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth > constraints.maxHeight;

                    final cards = [
                      _OptionCard(
                        icon: Icons.keyboard,
                        label: 'Con mi usuario',
                        onTap: () => context.go('/login/username'),
                      ),
                      _OptionCard(
                        icon: Icons.image,
                        label: 'Con pictogramas',
                        onTap: () => context.go('/login/pictograms'),
                      ),
                    ];

                    // Pantalla ancha: una al lado de otra. Alta: una encima
                    // de otra. En ambos casos se reparten el espacio, sin scroll.
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 800),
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
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _OptionCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: scheme.primaryContainer.withAlpha(140),
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onTap,
          child: Center(
            // FittedBox reduce el contenido si no cabe, en vez de desbordar.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 88, color: scheme.primary),
                    const SizedBox(height: 16),
                    Text(
                      label,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}