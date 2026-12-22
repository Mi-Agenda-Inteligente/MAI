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
import '../widgets/back_button.dart';
import '../widgets/login_pictos.dart';
import '../utils/class_utils.dart';
import 'student_accessibility_screen.dart';

// Cómo va a entrar el alumno que crea el profesor.
enum _CredentialMode { pictos, text }

/// Alta de usuario para la administradora (HU-38) y, en modo `studentOnly`,
/// para el profesor (solo alumnos).
/// Campos: usuario, contraseña, rol y clase.
/// - Si el rol es Alumno, el botón es "Siguiente": lleva a la pantalla de
///   opciones de accesibilidad, y la cuenta se crea allí.
/// - Con cualquier otro rol, el botón es "Crear usuario" y crea la cuenta aquí.
/// - En modo profesor (studentOnly), lo primero que se elige es cómo va a
///   entrar el alumno: con pictogramas o con texto. Con el botón de volver
///   se regresa a esa elección.
///   · Con pictogramas: se elige UN solo pictograma, que vale a la vez de
///     usuario y de contraseña (el alumno lo pulsa dos veces al entrar). Se
///     traduce a texto con loginTextOf, así que la cuenta creada aquí es la
///     misma con la que el alumno entra en el login con pictogramas.
///   · Con texto: usuario y contraseña se escriben, como siempre.
/// Al crear el usuario se cierra devolviendo `true`, para que el listado se recargue.
class UserFormScreen extends StatefulWidget {
  /// Si es true (profesor), solo se pueden crear alumnos: el rol va fijado
  /// y no se muestra el selector de rol.
  final bool studentOnly;

  /// Crea el formulario de alta de usuario; en modo profesor solo permite alumnos.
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

  // Modo profesor con pictogramas: el pictograma elegido (posición en
  // loginPictos). Es el usuario y también la contraseña.
  List<int> _pictos = [];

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
  // Solo la administradora puede crear clases y apuntar a gente en ellas.
  bool get _asksClass =>
      !widget.studentOnly &&
      (_role == UserRole.student || _role == UserRole.teacher);

  // Los alumnos pasan por la pantalla de accesibilidad antes de crearse.
  bool get _isStudent => _role == UserRole.student;

  // true si el profesor ha elegido crear la cuenta con pictogramas.
  // Lo pueden elegir el profesor y la administradora, solo para alumnos.
  bool get _usesPictos => _isStudent && _mode == _CredentialMode.pictos;

  // La pregunta inicial y la creación con pictogramas van centradas (es para
  // tablet). La creación con texto y la de la administradora, a la izquierda.
  bool get _centerLayout => widget.studentOnly && _mode != _CredentialMode.text;

  // true si el profesor está en un paso posterior a la elección (pictogramas
  // o texto): ahí, "volver" regresa a la elección en vez de salir.
  bool get _inModeStep => widget.studentOnly && _mode != null;

  // Usuario y contraseña tal y como se envían a la API. Con pictogramas
  // salen del pictograma elegido (los dos son el mismo texto); si no, de lo
  // escrito.
  String get _usernameValue =>
      _usesPictos ? loginTextOf(_pictos) : _username.text.trim();
  String get _passwordValue =>
      _usesPictos ? loginTextOf(_pictos) : _password.text;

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

  // region Volver

  // Botón o gesto de volver: en modo profesor, dentro de pictogramas o texto,
  // regresa a la elección; en cualquier otro caso, sale de la pantalla.
  void _back() {
    if (_inModeStep) {
      setState(() {
        _mode = null;
        _error = null;
      });
    } else {
      context.pop();
    }
  }

  // endregion

  // region Envío

  // La API da un 500 si el nombre ya existe en algunos casos, así que se
  // comprueba antes para poder avisar con un mensaje amable. Solo puede
  // hacerlo la administradora (GET /users es solo de administración).
  Future<bool> _usernameTaken(ApiClient api, String username) async {
    final existing = await api.getUsers(username: username);
    return existing.any(
      (u) => (u['username'] as String).toLowerCase() == username.toLowerCase(),
    );
  }

  // Apunta al usuario recién creado en la clase escrita, creando la clase si
  // no existe. La cuenta ya está creada, así que un fallo aquí no lanza error:
  // devuelve el aviso que hay que enseñar (null si todo ha ido bien).
  Future<String?> _assignClass(ApiClient api, String username) async {
    final name = _asksClass ? _className.text.trim() : '';
    if (name.isEmpty) return null;

    try {
      Future<int?> findClass() async {
        for (final c in await api.getClasses()) {
          if (classKey(c['nombre'] as String) == classKey(name)) {
            return (c['id'] as num).toInt();
          }
        }
        return null;
      }

      var classId = await findClass();
      if (classId == null) {
        await api.createClass(name);
        classId = await findClass();
      }

      // POST /users no se lee: el id se busca por el nombre de usuario.
      final users = await api.getUsers(username: username);
      final user = users.firstWhere(
        (u) =>
            (u['username'] as String).toLowerCase() == username.toLowerCase(),
      );
      await api.addUserToClass(user['id'] as String, classId!);
      return null;
    } catch (e) {
      debugPrint('No he podido asignar la clase: $e');
      return 'La cuenta se ha creado, pero no se ha podido añadir a la clase '
          '"$name". Añádela desde el apartado de clases.';
    }
  }

  Future<void> _showClassWarning(String message) => showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Entendido'),
        ),
      ],
    ),
  );

  // Alumnos: valida esta pantalla y pasa a la de opciones de accesibilidad,
  // donde se crea la cuenta. Si allí se crea, se cierra esta también.
  Future<void> _next() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    // Modo profesor con pictogramas: hay que haber elegido el pictograma.
    if (_usesPictos && _pictos.length != loginPictoLength) {
      setState(() => _error = 'Elige el pictograma del alumno.');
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
    String? classWarning;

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
            classWarning = await _assignClass(api, username);
          } on ApiException catch (e) {
            // 409 y 400 se arreglan en la primera pantalla: se avisa de ello.
            if (e.statusCode == 409) {
              throw ApiException(
                _usesPictos
                    ? 'Ya existe un alumno con ese pictograma. '
                          'Vuelve atrás y elige otro.'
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
    if (created != true || !mounted) return;
    if (classWarning != null) await _showClassWarning(classWarning!);
    if (mounted) context.pop(true);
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
          () =>
              _error = 'Ya existe un usuario con ese nombre. Prueba con otro.',
        );
        return;
      }

      await api.createUser(
        username: username,
        password: _passwordValue,
        role: _role!.apiName,
      );
      final classWarning = await _assignClass(api, username);
      if (!mounted) return;
      if (classWarning != null) await _showClassWarning(classWarning);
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

    // Título de la pantalla: depende del modo, para que el profesor no crea
    // que puede crear cualquier tipo de usuario.
    final title = widget.studentOnly ? 'Nuevo alumno' : 'Nuevo usuario';

    // El gesto de volver, dentro de pictogramas o texto, regresa a la
    // elección (igual que el botón).
    return PopScope(
      canPop: !_inModeStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leadingWidth: AppBackButton.width,
          leading: AppBackButton(onPressed: _saving ? null : _back),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: _centerLayout
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      // Título de la pantalla (antes iba en el AppBar). En el
                      // primer paso del profesor ya hay un encabezado propio
                      // ("¿Cómo va a entrar el alumno?"), así que no se repite.
                      if (!(widget.studentOnly && _mode == null)) ...[
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: theme.textTheme.headlineMedium,
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Profesor: lo primero es elegir cómo va a entrar el
                      // alumno (con pictogramas o con texto).
                      if (widget.studentOnly && _mode == null)
                        ..._buildModeChooser(theme)
                      else ...[
                        //Si el desplegable siguiera visible, el profesor podría cambiarlo a “Administradora”, y aunque la API
                        // lo rechazaría, la pantalla estaría ofreciendo algo que no puede hacer.
                        if (!widget.studentOnly) ...[
                          _buildRoleField(),
                          const SizedBox(height: 16),
                          // Administradora con un alumno: cómo va a entrar.
                          if (_isStudent) ...[
                            _buildModeSelector(theme),
                            const SizedBox(height: 16),
                          ],
                        ],

                        // Con pictogramas: un solo pictograma (usuario y
                        // contraseña). Con texto (o administradora): escritos.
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
      ),
    );
  }

  // Modo profesor con pictogramas: un único selector. El pictograma elegido
  // es a la vez el usuario y la contraseña. Se enseña la traducción a texto
  // para que el profesor sepa con qué entrará el alumno.
  List<Widget> _buildPictoCredentials(ThemeData theme) {
    return [
      Semantics(
        header: true,
        child: Text(
          'Pictograma del alumno',
          style: theme.textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Sirve de usuario y de contraseña: el alumno lo pulsa dos veces.',
        style: theme.textTheme.bodyLarge,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 16),
      PictoSequencePicker(
        value: _pictos,
        onChanged: (list) => setState(() {
          _error = null;
          _pictos = list;
        }),
        enabled: !_saving,
        textLabel: 'Usuario y contraseña',
      ),
    ];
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

  // Administradora: texto (por defecto) o pictograma.
  Widget _buildModeSelector(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('¿Cómo va a entrar el alumno?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<_CredentialMode>(
          segments: const [
            ButtonSegment(
              value: _CredentialMode.text,
              icon: Icon(Icons.keyboard),
              label: Text('Con texto'),
            ),
            ButtonSegment(
              value: _CredentialMode.pictos,
              icon: Icon(Icons.image),
              label: Text('Con pictograma'),
            ),
          ],
          selected: {_mode ?? _CredentialMode.text},
          style: SegmentedButton.styleFrom(minimumSize: const Size(0, 56)),
          onSelectionChanged: _saving
              ? null
              : (selection) => setState(() {
                  _mode = selection.first;
                  _error = null;
                }),
        ),
      ],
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

  // Clase: opcional para alumnos y profesores. Si no existe, se crea (ver
  // _assignClass).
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