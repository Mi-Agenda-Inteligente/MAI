import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';

/// Login del personal: administración, profesores y familiares (HU-57).
class LoginStaffScreen extends StatefulWidget {
  /// Crea la pantalla de acceso del personal.
  const LoginStaffScreen({super.key});

  @override
  State<LoginStaffScreen> createState() => _LoginStaffScreenState();
}

class _LoginStaffScreenState extends State<LoginStaffScreen> {
  // region Estado

  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();

  // true mientras se espera a la API.
  bool _loading = false;

  // Contraseña oculta o visible.
  bool _hidePassword = true;

  // Mensaje amable si algo falla (null = sin error).
  String? _error;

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

  // Valida el formulario y llama a Session.login (POST /auth/login).
  Future<void> _submit() async {
    // Si algún campo no es válido, se muestran sus errores y se para.
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await context.read<Session>().login(
        _username.text.trim(),
        _password.text,
      );
      // El router redirige solo al detectar la sesión iniciada.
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
        // Flecha para volver a la pantalla inicial de login.
        leading: AppBackButton(onPressed: () => context.go('/login')),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Título.
                    Semantics(
                      header: true,
                      child: Text(
                        '¡Bienvenido!\nInicia sesión:',
                        style: theme.textTheme.headlineMedium,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 32),

                    // Campo de usuario.
                    Text('Usuario:', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _username,
                      autofillHints: const [AutofillHints.username],
                      textInputAction: TextInputAction.next,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Escribe tu usuario.'
                          : null,
                    ),
                    const SizedBox(height: 24),

                    // Campo de contraseña, con ojo para mostrarla u ocultarla.
                    Text('Contraseña:', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _password,
                      obscureText: _hidePassword,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _submit(),
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'Escribe tu contraseña.'
                          : null,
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

                    // Enlace de recuperar contraseña (aún sin pantalla).
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () {
                          // TODO: pantalla de recuperar contraseña
                          // (pendiente de prototipo y API).
                        },
                        child: Text(
                          '¿Has olvidado tu contraseña?',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),

                    // Mensaje de error (el lector de pantalla lo anuncia).
                    if (_error != null) ...[
                      const SizedBox(height: 8),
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
                    const SizedBox(height: 24),

                    // Botón: se desactiva y muestra ruedecita al cargar.
                    FilledButton(
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 3),
                            )
                          : const Text('Iniciar sesión'),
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

  // endregion
}
