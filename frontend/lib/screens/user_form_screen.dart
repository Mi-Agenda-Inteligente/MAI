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
import '../widgets/login_pictos.dart';
import 'student_accessibility_screen.dart';

// Cómo va a entrar el alumno que crea el profesor.
enum _CredentialMode { pictos, text }

// Alta de usuario para la administradora (HU-38) y, en modo `studentOnly`,
// para el profesor (solo alumnos).
// Campos: usuario, contraseña, rol y clase.
// - Si el rol es Alumno, el botón es "Siguiente": lleva a la pantalla de
//   opciones de accesibilidad, y la cuenta se crea allí.
// - Con cualquier otro rol, el botón es "Crear usuario" y crea la cuenta aquí.
// - En modo profesor (studentOnly), lo primero que se elige es cómo va a
//   entrar el alumno: con pictogramas o con texto.
//   · Con pictogramas: usuario y contraseña se eligen como los usa el alumno
//     para entrar (login con pictogramas). Se traducen a texto con
//     loginTextOf, así que la cuenta creada aquí es la misma con la que el
//     alumno entra allí.
//   · Con texto: usuario y contraseña se escriben, como siempre.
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

  // Modo profesor: pictogramas elegidos para el usuario y la contraseña
  // (posiciones de loginPictos).
  List<int> _userPictos = [];
  List<int> _passPictos = [];

  // Modo profesor: cómo va a entrar el alumno (null = todavía sin elegir; es
  // lo primero que se pregunta).
  _CredentialMode? _mode;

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

  // true si el profesor ha elegido crear la cuenta con pictogramas.
  bool get _usesPictos =>
      widget.studentOnly && _mode == _CredentialMode.pictos;

  // La pregunta inicial y la creación con pictogramas van centradas (es para
  // tablet). La creación con texto y la de la administradora, a la izquierda.
  bool get _centerLayout =>
      widget.studentOnly && _mode != _CredentialMode.text;

  // Usuario y contraseña tal y como se envían a la API. Con pictogramas
  // salen de ellos; si no, de lo escrito.
  String get _usernameValue =>
      _usesPictos ? loginTextOf(_userPictos) : _username.text.trim();
  String get _passwordValue =>
      _usesPictos ? loginTextOf(_passPictos) : _password.text;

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

    // Modo profesor: hacen falta todos los pictogramas de usuario y contraseña.
    if (_usesPictos &&
        (_userPictos.length != loginPictoLength ||
            _passPictos.length != loginPictoLength)) {
      setState(
            () => _error =
        'Elige $loginPictoLength pictogramas para el usuario y '
            '$loginPictoLength para la contraseña.',
      );
      return;
    }

    setState(() => _error = null);
    final session = context.read<Session>();
    final username = _usernameValue;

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
    final password = _passwordValue;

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
                _usesPictos
                    ? 'Ya existe un alumno con ese usuario. '
                    'Vuelve atrás y elige otros pictogramas.'
                    : 'Ya existe un usuario con ese nombre. '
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
    final username = _usernameValue;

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
        password: _passwordValue,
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
          alignment: _centerLayout ? Alignment.topCenter : Alignment.topLeft,
          child: ConstrainedBox(
            // Con pictogramas hace falta más ancho para poner usuario y
            // contraseña uno al lado del otro.
            constraints: BoxConstraints(maxWidth: _usesPictos ? 1100 : 600),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: _centerLayout
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    // Profesor: lo primero es elegir cómo va a entrar el
                    // alumno (con pictogramas o con texto).
                    if (widget.studentOnly && _mode == null)
                      ..._buildModeChooser(theme)
                    else ...[
                      // Profesor: permite volver a cambiar la forma de entrar.
                      if (widget.studentOnly) ...[
                        Align(
                          alignment: _usesPictos
                              ? Alignment.center
                              : Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _saving
                                ? null
                                : () => setState(() {
                              _mode = null;
                              _error = null;
                            }),
                            icon: const Icon(Icons.swap_horiz),
                            label: Text(
                              _usesPictos
                                  ? 'Cambiar: crear con texto'
                                  : 'Cambiar: crear con pictogramas',
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],

                      //Si el desplegable siguiera visible, el profesor podría cambiarlo a “Administradora”, y aunque la API
                      // lo rechazaría, la pantalla estaría ofreciendo algo que no puede hacer.
                      if (!widget.studentOnly) ...[
                        _buildRoleField(),
                        const SizedBox(height: 16),
                      ],

                      // Con pictogramas: usuario y contraseña con pictogramas.
                      // Con texto (o administradora): escritos.
                      if (_usesPictos)
                        ..._buildPictoCredentials(theme)
                      else ...[
                        _buildUsernameField(),
                        const SizedBox(height: 16),
                        _buildPasswordField(),
                      ],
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
                            textAlign: _usesPictos
                                ? TextAlign.center
                                : TextAlign.start,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      _buildButtons(),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Modo profesor: dos selectores de pictogramas, uno para el usuario y otro
  // para la contraseña. Se enseña la traducción a texto de los dos, porque
  // el profesor tiene que saber con qué combinación entrará el alumno (en
  // el login del alumno la contraseña no se enseña).
  //
  // En tablet (ancho suficiente) van uno al lado del otro: el usuario a la
  // izquierda y la contraseña a la derecha. Si la pantalla es estrecha, uno
  // debajo del otro.
  List<Widget> _buildPictoCredentials(ThemeData theme) {
    final user = _buildCredentialBlock(
      theme,
      title: 'Pictogramas del usuario',
      textLabel: 'Usuario',
      value: _userPictos,
      onChanged: (list) => setState(() {
        _error = null;
        _userPictos = list;
      }),
    );
    final password = _buildCredentialBlock(
      theme,
      title: 'Pictogramas de la contraseña',
      textLabel: 'Contraseña',
      value: _passPictos,
      onChanged: (list) => setState(() {
        _error = null;
        _passPictos = list;
      }),
    );

    return [
      LayoutBuilder(
        builder: (context, constraints) {
          // Cada bloque necesita unos 340 px (tres casillas y el botón de
          // borrar), más 32 px de separación.
          if (constraints.maxWidth >= 720) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: user),
                const SizedBox(width: 32),
                Expanded(child: password),
              ],
            );
          }
          return Column(
            children: [user, const SizedBox(height: 40), password],
          );
        },
      ),
    ];
  }

  // Título y selector de pictogramas de un campo (usuario o contraseña).
  Widget _buildCredentialBlock(
      ThemeData theme, {
        required String title,
        required String textLabel,
        required List<int> value,
        required ValueChanged<List<int>> onChanged,
      }) {
    return Column(
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 16),
        PictoSequencePicker(
          value: value,
          onChanged: onChanged,
          enabled: !_saving,
          textLabel: textLabel,
        ),
      ],
    );
  }

  // Modo profesor, lo primero que se ve: elegir cómo va a entrar el alumno.
  List<Widget> _buildModeChooser(ThemeData theme) {
    return [
      Semantics(
        header: true,
        child: Text(
          '¿Cómo va a entrar el alumno?',
          style: theme.textTheme.titleLarge,
        ),
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: () => setState(() => _mode = _CredentialMode.pictos),
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 72),
        ),
        icon: const Icon(Icons.image, size: 28),
        label: const Text('Con pictogramas'),
      ),
      const SizedBox(height: 16),
      FilledButton.tonalIcon(
        onPressed: () => setState(() => _mode = _CredentialMode.text),
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 72),
        ),
        icon: const Icon(Icons.keyboard, size: 28),
        label: const Text('Con texto'),
      ),
      const SizedBox(height: 24),
      TextButton(
        onPressed: () => context.pop(),
        style: TextButton.styleFrom(minimumSize: const Size(0, 56)),
        child: const Text('Cancelar'),
      ),
    ];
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
      mainAxisSize: MainAxisSize.min,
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