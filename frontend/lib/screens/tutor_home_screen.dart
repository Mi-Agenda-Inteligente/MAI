// ╔══════════════════════════════════════════════════════════════════╗
// ║                                                                  ║
// ║               P R O V I S I O N A L                              ║
// ║                                                                  ║
// ║   Esta pantalla NO está prototipada ni diseñada.                 ║
// ║   Es solo un marcador de sitio para que el router tenga          ║
// ║   un destino válido cuando entra un tutor (profesor/familiar).   ║
// ║                                                                  ║
// ║   TODO: sustituir por el diseño real cuando el grupo lo defina   ║
// ║         y la API tenga un endpoint de "mis alumnos".             ║
// ║                                                                  ║
// ╚══════════════════════════════════════════════════════════════════╝

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/session.dart';

// Pantalla de inicio del tutor (profesor o familiar).
class TutorHomeScreen extends StatelessWidget {
  const TutorHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        actions: [
          // Cierra la sesión y el router vuelve al login.
          TextButton(onPressed: session.logout, child: const Text('Salir')),
        ],
      ),
      body: SafeArea(
        // Regla general: menús de tutor/admin alineados a la izquierda.
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Semantics(
              header: true,
              child: Text(
                'Hola, ${session.displayName}',
                style: text.headlineMedium,
              ),
            ),
          ),
        ),
      ),
    );
  }
}