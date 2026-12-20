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
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';

/// Login del alumno escribiendo su usuario y contraseña (HU-58).
class LoginUsernameScreen extends StatefulWidget {
  /// Crea la pantalla de acceso con usuario y contraseña.
  const LoginUsernameScreen({super.key});

  @override
  State<LoginUsernameScreen> createState() => _LoginUsernameScreenState();
}

class _LoginUsernameScreenState extends State<LoginUsernameScreen> {
  // region Estado

  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _hidePassword = true; // ojo para mostrar/ocultar la contraseña
  bool _loading = false; // true mientras se espera a la API
  String? _error; // mensaje amable si algo falla

  // endregion

  // region Ciclo de vida

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  // endregion

  // region Iniciar sesión

  Future<void> _enter() async {
    final name = _username.text.trim();

    // Validación básica antes de llamar a la API.
    if (name.isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Escribe tu usuario y tu contraseña.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Si va bien, el router redirige solo según el rol.
      await context.read<Session>().login(name, _password.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: () => context.go('/login')),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Escribe tu usuario',
                      style: theme.textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Campo de usuario.
                  Text('Usuario:', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _username,
                    style: theme.textTheme.titleLarge,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 24),

                  // Campo de contraseña.
                  Text('Contraseña:', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _password,
                    obscureText: _hidePassword,
                    style: theme.textTheme.titleLarge,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _enter(),
                    decoration: InputDecoration(
                      suffixIcon: IconButton(
                        tooltip: _hidePassword
                            ? 'Mostrar contraseña'
                            : 'Ocultar contraseña',
                        icon: Icon(
                          _hidePassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                        onPressed: () =>
                            setState(() => _hidePassword = !_hidePassword),
                      ),
                    ),
                  ),

                  // Mensaje de error (el lector de pantalla lo anuncia).
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),

                  // Botón: se desactiva y muestra ruedecita al cargar.
                  FilledButton(
                    onPressed: _loading ? null : _enter,
                    child: _loading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 3),
                          )
                        : const Text('Entrar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // endregion
}
