import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import 'student_accessibility_screen.dart';

/// Edición de un usuario para la administradora (HU-40 y HU-56): nombre de
/// usuario y rol. Mismo estilo que el formulario de alta.
/// Las clases no se editan aquí: se gestionan desde la pantalla de Clases.
/// Ojo: al cambiar de rol, la API quita al usuario de todas sus clases.
/// Si el rol elegido es Alumno (lo fuera ya o vaya a serlo), el botón es
/// "Siguiente" y lleva a la pantalla de opciones de accesibilidad, donde se
/// guarda todo. Con cualquier otro rol, el botón es "Guardar".
/// Al guardar con éxito vuelve atrás con `true`, para que el listado se recargue.
class UserEditScreen extends StatefulWidget {
  /// Usuario que se edita. Sus datos se piden a la API con este id.
  final String userId;

  /// Crea la pantalla de edición del usuario indicado.
  const UserEditScreen({super.key, required this.userId});

  @override
  State<UserEditScreen> createState() => _UserEditScreenState();
}

class _UserEditScreenState extends State<UserEditScreen> {
  // region Estado

  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();

  // Datos del usuario tal y como están guardados (null hasta que cargan).
  // Sirven para saber qué ha cambiado la administradora.
  AppUser? _original;

  // Opciones de accesibilidad guardadas (solo tienen valores si ya es alumno).
  Map<String, AccessibilityValue>? _originalOptions;

  // Opciones de personalización guardadas (confeti, tamaño de letra y tema).
  Map<String, dynamic>? _originalPersonalization;

  // Rol elegido en el desplegable.
  UserRole? _role;

  // Mientras carga se muestra una ruedecita.
  bool _loading = true;

  // Mensaje de error si falla la carga (null = sin error).
  String? _loadError;

  // Mientras se guarda, el botón enseña una ruedecita.
  bool _saving = false;

  // Mensaje de error al guardar (null = sin error).
  String? _error;

  // true si el rol elegido es Alumno: en ese caso hay que pasar por las
  // opciones de accesibilidad antes de guardar (aunque ya fuera alumno).
  bool get _isStudentRole => _role == UserRole.student;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  // endregion

  // region Carga de datos

  // Pide el usuario a GET /users/{id} y rellena el formulario. Si es alumno,
  // la respuesta trae también sus opciones de accesibilidad.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final api = context.read<Session>().api;
      final data = await api.getUser(widget.userId);
      if (!mounted) return;
      final user = AppUser.fromJson(data);
      final options = data['opciones_accesibilidad'];
      setState(() {
        _original = user;
        _role = user.role;
        _username.text = user.username;
        _originalOptions = accessibilityFromApi(
          options is Map<String, dynamic> ? options : null,
        );
        _originalPersonalization = personalizationFromApi(data);
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) context.read<Session>().logout();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // endregion

  // region Guardar

  // La API da un 500 si el nombre ya existe en algunos casos, así que se
  // comprueba antes (igual que en el alta). Se ignora al propio usuario.
  Future<bool> _usernameTaken(
    ApiClient api,
    String username,
    String ownId,
  ) async {
    final existing = await api.getUsers(username: username);
    return existing.any(
      (u) =>
          u['id'] != ownId &&
          (u['username'] as String).toLowerCase() == username.toLowerCase(),
    );
  }

  // Guarda solo lo que ha cambiado (para roles que no son Alumno):
  //  1) el nombre, comprobando antes que no esté cogido;
  //  2) el rol (POST /users/{id}/role), que es lo que más puede fallar;
  //  3) el nombre (POST /users/{id}).
  Future<void> _save() async {
    final original = _original;
    final role = _role;
    if (original == null || role == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final username = _username.text.trim();

    // Qué ha cambiado respecto a lo guardado.
    final roleChanged = role != original.role;
    final usernameChanged = username != original.username;

    // Sin cambios: se vuelve atrás sin llamar a la API.
    if (!roleChanged && !usernameChanged) {
      context.pop();
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final session = context.read<Session>();

    try {
      final api = session.api;

      if (usernameChanged && await _usernameTaken(api, username, original.id)) {
        if (!mounted) return;
        setState(
          () =>
              _error = 'Ya existe un usuario con ese nombre. Prueba con otro.',
        );
        return;
      }

      // Rol. La API quita al usuario de todas sus clases al cambiarlo.
      if (roleChanged) {
        await api.changeRole(original.id, role.apiName);
        // Ya está guardado: si lo siguiente falla y se reintenta, no se
        // vuelve a cambiar el rol.
        _original = AppUser(
          id: original.id,
          username: original.username,
          role: role,
          classes: const [],
        );
      }

      // Nombre.
      if (usernameChanged) {
        await api.updateUser(original.id, username: username);
      }

      if (!mounted) return;
      // Volvemos al listado avisando de que se ha guardado.
      context.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      // El texto del 409 (último administrador) ya viene listo desde
      // ApiClient.changeRole.
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) session.logout();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Cuando el rol elegido es Alumno: se valida el nombre y se abre la pantalla
  // de opciones de accesibilidad. Allí, al confirmar, se guardan a la vez el
  // nombre (si cambió) y las opciones, y antes el cambio de rol si el usuario
  // no era alumno. Si ya lo era, la pantalla arranca con sus opciones
  // guardadas, así que se puede continuar sin tocar nada.
  // Si se guarda, se cierra esta pantalla también.
  Future<void> _next() async {
    final original = _original;
    if (original == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final username = _username.text.trim();
    final usernameChanged = username != original.username;
    final alreadyStudent = original.role == UserRole.student;
    final session = context.read<Session>();
    final api = session.api;

    // El nombre se comprueba aquí, antes de pasar a la otra pantalla.
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (usernameChanged && await _usernameTaken(api, username, original.id)) {
        if (!mounted) return;
        setState(
          () =>
              _error = 'Ya existe un usuario con ese nombre. Prueba con otro.',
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

    if (!mounted) return;

    // Se recuerda si el rol ya se cambió, para que un reintento (si falla la
    // segunda llamada) no lo repita.
    var roleAlreadyChanged = false;

    final saved = await context.push<bool>(
      '/admin/users/${original.id}/edit/accessibility',
      extra: AccessibilityArgs(
        username: username,
        confirmLabel: 'Guardar cambios',
        // Si ya era alumno, se ven sus opciones guardadas; si no, todas en
        // "Vacío" para que las elija.
        initialValues: alreadyStudent ? _originalOptions : null,
        initialPersonalization: alreadyStudent
            ? _originalPersonalization
            : null,
        onConfirm: (options) async {
          // 1) Rol: pasa a Alumno (solo si no lo era).
          if (!alreadyStudent && !roleAlreadyChanged) {
            await api.changeRole(original.id, UserRole.student.apiName);
            roleAlreadyChanged = true;
            _original = AppUser(
              id: original.id,
              username: original.username,
              role: UserRole.student,
              classes: const [],
            );
          }
          // 2) Opciones de accesibilidad (y el nombre, si cambió). Solo se
          // pueden guardar cuando el usuario ya es alumno.
          await api.updateUser(
            original.id,
            username: usernameChanged ? username : null,
            accessibilityOptions: options,
          );
        },
      ),
    );

    // Si se guardó, volvemos al listado avisando de ello.
    if (saved == true && mounted) context.pop(true);
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: _saving ? null : () => context.pop()),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: _buildBody(),
          ),
        ),
      ),
    );
  }

  // Contenido: cargando, error de carga o el formulario.
  Widget _buildBody() {
    final theme = Theme.of(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(_loadError!, style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _load, child: const Text('Reintentar')),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Título de la pantalla (antes iba en el AppBar).
            Semantics(
              header: true,
              child: Text(
                'Editar usuario',
                style: theme.textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: 24),

            _buildUsernameField(),
            const SizedBox(height: 16),
            _buildRoleField(),

            // region Campos que la pantalla aún no tiene
            // Las clases se gestionan desde la pantalla de Clases.
            // TODO: foto del usuario (la API admite `foto` en base64, falta
            //  decidir cómo se elige).
            // TODO: cambiar la contraseña (la API tiene POST /users/{id}/password).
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

  // Desplegable de rol. Quien edita su propia cuenta no puede cambiarse el
  // rol: su sesión guarda el rol con el que entró y se quedaría desactualizada.
  Widget _buildRoleField() {
    final isSelf = widget.userId == context.watch<Session>().user?.id;
    final original = _original;

    // Al cambiar de rol, la API quita al usuario de sus clases: se avisa.
    final losesClasses =
        original != null &&
        _role != original.role &&
        original.classes.isNotEmpty;

    return DropdownButtonFormField<UserRole>(
      value: _role,
      decoration: InputDecoration(
        labelText: 'Rol',
        helperText: isSelf
            ? 'No puedes cambiar tu propio rol.'
            : losesClasses
            ? 'Al cambiar el rol, se quitará a este usuario de sus clases.'
            : null,
        helperMaxLines: 2,
      ),
      items: [
        for (final r in UserRole.values)
          DropdownMenuItem(value: r, child: Text(r.label)),
      ],
      onChanged: (_saving || isSelf) ? null : (r) => setState(() => _role = r),
      validator: (r) => r == null ? 'Elige un rol.' : null,
    );
  }

  // Botones de guardar y cancelar (altura mínima de 56 px). Con rol Alumno,
  // el botón dice "Siguiente" y abre las opciones de accesibilidad.
  Widget _buildButtons() {
    return Row(
      children: [
        FilledButton(
          onPressed: _saving ? null : (_isStudentRole ? _next : _save),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_isStudentRole ? 'Siguiente' : 'Guardar'),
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
