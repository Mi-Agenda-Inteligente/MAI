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
import 'student_accessibility_screen.dart';

// Alta de usuario para la administradora (HU-38) y, en modo `studentOnly`,
// para el profesor (solo alumnos).
// Campos: usuario, contraseña, rol y clase.
// - Si el rol es Alumno, el botón es "Siguiente": lleva a la pantalla de
//   opciones de accesibilidad, y la cuenta se crea allí.
// - Con cualquier otro rol, el botón es "Crear usuario" y crea la cuenta aquí.
// Al crear el usuario se cierra devolviendo `true`, para que el listado se recargue.
class UserFormScreen extends StatefulWidget {
  // Si es true (profesor), solo se pueden crear alumnos: el rol va fijado
  // y no se muestra el selector de rol.
  final bool studentOnly;

  const UserFormScreen({super.key, this.studentOnly = false});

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

  // Los alumnos pasan por la pantalla de accesibilidad antes de crearse.
  bool get _isStudent => _role == UserRole.student;

  // endregion

  // region Ciclo de vida

  // Se ejecuta una sola vez, al crear la pantalla.
  // En modo profesor (studentOnly) el rol ya va elegido: Alumno. Si no se
  // hiciera aquí, el selector de rol está oculto y _role se quedaría en null.
  //Osea aqui digo, lo que se va a crear es rol alumno si o si
  @override
  void initState() {
    super.initState();
    // Modo profesor: el rol ya viene elegido.
    if (widget.studentOnly) _role = UserRole.student;
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _className.dispose();
    super.dispose();
  }

  // endregion

  // region Envío

  // La API da un 500 si el nombre ya existe en algunos casos, así que se
  // comprueba antes para poder avisar con un mensaje amable. Solo puede
  // hacerlo la administradora (GET /users es solo de administración).
  Future<bool> _usernameTaken(ApiClient api, String username) async {
    final existing = await api.getUsers(username: username);
    return existing.any(
          (u) =>
      (u['username'] as String).toLowerCase() == username.toLowerCase(),
    );
  }

  // Alumnos: valida esta pantalla y pasa a la de opciones de accesibilidad,
  // donde se crea la cuenta. Si allí se crea, se cierra esta también.
  Future<void> _next() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _error = null);
    final session = context.read<Session>();
    final username = _username.text.trim();

    // La administradora comprueba aquí que el nombre esté libre. El profesor
    // no puede consultar GET /users, así que se lo salta: si el nombre existe,
    // la API contestará 409 al crear y la otra pantalla lo explicará.
    if (!widget.studentOnly) {
      setState(() => _saving = true);
      try {
        if (await _usernameTaken(session.api, username)) {
          if (!mounted) return;
          setState(
                () => _error =
            'Ya existe un usuario con ese nombre. Prueba con otro.',
          );
          return;
        }
      } on ApiException catch (e) {
        if (!mounted) return;
        setState(() => _error = e.message);
        // Si la sesión caducó, se cierra y el router vuelve al login.
        if (e.isUnauthorized) session.logout();
        return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }

    if (!mounted) return;

    // Segunda pantalla. Esta se queda debajo, así que con "Atrás" no se
    // pierde nada de lo escrito.
    // La cuenta se crea al confirmar en la segunda pantalla, con lo escrito
    // aquí y las opciones de accesibilidad que se elijan allí.
    final api = session.api;
    final password = _password.text;

    final created = await context.push<bool>(
      widget.studentOnly
          ? '/tutor/users/new/accessibility'
          : '/admin/users/new/accessibility',
      extra: AccessibilityArgs(
        username: username,
        confirmLabel: 'Crear alumno',
        onConfirm: (options) async {
          try {
            await api.createUser(
              username: username,
              password: password,
              role: UserRole.student.apiName,
              accessibilityOptions: options,
            );
          } on ApiException catch (e) {
            // 409 y 400 se arreglan en la primera pantalla: se avisa de ello.
            if (e.statusCode == 409) {
              throw ApiException(
                'Ya existe un usuario con ese nombre. '
                    'Vuelve atrás y prueba con otro.',
                statusCode: 409,
              );
            }
            if (e.statusCode == 400) {
              throw ApiException(
                'El nombre o la contraseña no son válidos. '
                    'Vuelve atrás y revísalos.',
                statusCode: 400,
              );
            }
            rethrow;
          }
        },
      ),
    );
    // Si la cuenta se creó, volvemos al listado avisando de ello.
    if (created == true && mounted) context.pop(true);
  }

  // Resto de roles: valida el formulario y crea el usuario con POST /users.
  // (Los alumnos no pasan por aquí: se crean desde la pantalla siguiente.)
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

      if (await _usernameTaken(api, username)) {
        if (!mounted) return;
        setState(
              () => _error =
          'Ya existe un usuario con ese nombre. Prueba con otro.',
        );
        return;
      }

      await api.createUser(
        username: username,
        password: _password.text,
        role: _role!.apiName,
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
      //Ahora el título pasa de ser un texto fijo a uno que depende del modo.
      //Por qué: si el profesor abre una pantalla que dice “Nuevo usuario”, puede pensar que puede crear cualquier tipo de usuario.
      appBar: AppBar(
        title: Text(widget.studentOnly ? 'Nuevo alumno' : 'Nuevo usuario'),
      ),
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
                    //Si el desplegable siguiera visible, el profesor podría cambiarlo a “Administradora”, y aunque la API
                    // lo rechazaría, la pantalla estaría ofreciendo algo que no puede hacer.
                    if (!widget.studentOnly) ...[
                      _buildRoleField(),
                      const SizedBox(height: 16),
                    ],
                    _buildUsernameField(),
                    const SizedBox(height: 16),
                    _buildPasswordField(),
                    if (_asksClass) ...[
                      const SizedBox(height: 16),
                      _buildClassField(),
                    ],

                    // region Campos del prototipo que la API aún no tiene
                    // TODO: foto del usuario (la API admite `foto` en base64,
                    //  falta decidir cómo se elige).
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

  // Clase: opcional para alumnos y para profesores.
  // OJO: la API actual ya no admite `class` al crear un usuario (solo al
  // editarlo), así que lo que se escriba aquí NO se envía.
  // TODO: decidir qué es `class` (la tabla Clase está vacía y el listado
  //  mostrará "ninguna" aunque se rellene) y si este campo se queda.
  Widget _buildClassField() {
    return TextFormField(
      controller: _className,
      enabled: !_saving,
      decoration: const InputDecoration(labelText: 'Clase (opcional)'),
    );
  }

  // Botones de siguiente/crear y cancelar (altura mínima de 56 px).
  // Con rol Alumno (también en modo profesor) el botón dice "Siguiente";
  // con cualquier otro rol, "Crear usuario".
  Widget _buildButtons() {
    return Row(
      children: [
        FilledButton(
          onPressed: _saving ? null : (_isStudent ? _next : _submit),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          child: _saving
              ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
              : Text(_isStudent ? 'Siguiente' : 'Crear usuario'),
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