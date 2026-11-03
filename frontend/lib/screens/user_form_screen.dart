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
import '../models/app_user.dart';
import '../state/session.dart';

// Alta de usuario para la administradora (HU-38).
// Solo tiene los campos que admite la API: usuario, contraseña, rol y clase.
// Al crear el usuario se cierra devolviendo `true`, para que el listado se recargue.
class UserFormScreen extends StatefulWidget {
  const UserFormScreen({super.key});

  @override
  State<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends State<UserFormScreen> {
  // region Estado

  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _className = TextEditingController();

  // Rol elegido (null hasta que se elige uno).
  UserRole? _role;

  // Muestra u oculta la contraseña mientras se escribe.
  bool _showPassword = false;

  // Mientras se envía, el botón enseña una ruedecita.
  bool _saving = false;

  // Mensaje de error de la API (null = sin error).
  String? _error;

  // La clase solo se pide a alumnos y profesores.
  bool get _asksClass =>
      _role == UserRole.student || _role == UserRole.teacher;

  // endregion

  // region Ciclo de vida

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _className.dispose();
    super.dispose();
  }

  // endregion

  // region Envío

  // Valida el formulario y crea el usuario con POST /users.
  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    final session = context.read<Session>();
    final username = _username.text.trim();

    try {
      final api = session.api;

      // La API da un 500 si el nombre ya existe, así que lo comprobamos antes
      // para poder avisar con un mensaje amable.
      final existing = await api.getUsers(username: username);
      final taken = existing.any(
            (u) => (u['username'] as String).toLowerCase() == username.toLowerCase(),
      );
      if (taken) {
        if (!mounted) return;
        setState(
              () => _error = 'Ya existe un usuario con ese nombre. Prueba con otro.',
        );
        return;
      }

      await api.createUser(
        username: username,
        password: _password.text,
        role: _role!.apiName,
        className: _asksClass ? _className.text.trim() : null,
      );
      if (!mounted) return;
      // Volvemos al listado avisando de que se ha creado.
      context.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo usuario')),
      body: SafeArea(
        // Regla general: menús de tutor/admin alineados a la izquierda.
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildRoleField(),
                    const SizedBox(height: 16),
                    _buildUsernameField(),
                    const SizedBox(height: 16),
                    _buildPasswordField(),
                    if (_asksClass) ...[
                      const SizedBox(height: 16),
                      _buildClassField(),
                    ],

                    // region Campos del prototipo que la API aún no tiene
                    // TODO: foto del usuario (la API admite `foto`, falta decidir
                    //  cómo se elige).
                    // TODO: nombre y correo (la API solo tiene `username`).
                    // TODO: ajustes por defecto, tipografía y colores (HU-21).
                    // endregion

                    const SizedBox(height: 24),
                    if (_error != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    _buildButtons(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Desplegable de rol.
  Widget _buildRoleField() {
    return DropdownButtonFormField<UserRole>(
      value: _role,
      decoration: const InputDecoration(labelText: 'Rol'),
      items: [
        for (final r in UserRole.values)
          DropdownMenuItem(value: r, child: Text(r.label)),
      ],
      onChanged: _saving ? null : (r) => setState(() => _role = r),
      validator: (r) => r == null ? 'Elige un rol.' : null,
    );
  }

  // Nombre de usuario (la API no tiene "nombre" ni "correo").
  Widget _buildUsernameField() {
    return TextFormField(
      controller: _username,
      enabled: !_saving,
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(labelText: 'Usuario'),
      validator: (v) => (v == null || v.trim().isEmpty)
          ? 'Escribe un nombre de usuario.'
          : null,
    );
  }

  // Contraseña, con botón para verla u ocultarla.
  Widget _buildPasswordField() {
    return TextFormField(
      controller: _password,
      enabled: !_saving,
      obscureText: !_showPassword,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: 'Contraseña',
        suffixIcon: IconButton(
          tooltip: _showPassword ? 'Ocultar contraseña' : 'Mostrar contraseña',
          onPressed: () => setState(() => _showPassword = !_showPassword),
          icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
        ),
      ),
      validator: (v) =>
      (v == null || v.isEmpty) ? 'Escribe una contraseña.' : null,
    );
  }

  // Clase: obligatoria para alumnos, opcional para profesores.
  Widget _buildClassField() {
    final isStudent = _role == UserRole.student;
    return TextFormField(
      controller: _className,
      enabled: !_saving,
      decoration: InputDecoration(
        labelText: isStudent ? 'Clase' : 'Clase (opcional)',
      ),
      // La API da un 500 si falta la clase de un alumno, por eso se valida aquí.
      // TODO: decidir qué es `class` (la tabla Clase está vacía y el listado
      //  mostrará "ninguna" aunque se rellene).
      validator: (v) => (isStudent && (v == null || v.trim().isEmpty))
          ? 'Los alumnos necesitan una clase.'
          : null,
    );
  }

  // Botones de crear y cancelar (altura mínima de 56 px).
  Widget _buildButtons() {
    return Row(
      children: [
        FilledButton(
          onPressed: _saving ? null : _submit,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          child: _saving
              ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
              : const Text('Crear usuario'),
        ),
        const SizedBox(width: 12),
        TextButton(
          onPressed: _saving ? null : () => context.pop(),
          style: TextButton.styleFrom(minimumSize: const Size(0, 56)),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }

// endregion
}