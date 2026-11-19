import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/app_user.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';

// Edición de un usuario para la administradora (HU-40 y HU-56): nombre de
// usuario y rol. Mismo estilo que el formulario de alta.
// La clase se deja fuera por ahora (ver el TODO del formulario).
// Al guardar con éxito vuelve atrás con `true`, para que el listado se recargue.
class UserEditScreen extends StatefulWidget {
  /// Usuario que se edita. Sus datos se piden a la API con este id.
  final String userId;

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

  // Pide el usuario a GET /users/{id} y rellena el formulario.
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
      setState(() {
        _original = user;
        _role = user.role;
        _username.text = user.username;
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

  // Valida y guarda solo lo que ha cambiado:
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

      // La API da un 500 si el nombre ya existe, así que se comprueba antes
      // para poder avisar con un mensaje amable (igual que en el alta).
      if (usernameChanged) {
        final existing = await api.getUsers(username: username);
        final taken = existing.any(
              (u) =>
          u['id'] != original.id &&
              (u['username'] as String).toLowerCase() ==
                  username.toLowerCase(),
        );
        if (taken) {
          if (!mounted) return;
          setState(
                () => _error =
            'Ya existe un usuario con ese nombre. Prueba con otro.',
          );
          return;
        }
      }

      // Rol. No se envía clase (se deja para más adelante).
      if (roleChanged) {
        await api.changeRole(original.id, role.apiName);
        // Ya está guardado: si lo siguiente falla y se reintenta, no se
        // vuelve a cambiar el rol.
        _original = AppUser(
          id: original.id,
          username: original.username,
          role: role,
          className: original.className,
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
      setState(() {
        // 422: ese rol necesita datos que aquí no se piden (la clase).
        // TODO: quitar este caso cuando se resuelva el tema de las clases.
        _error = e.statusCode == 422
            ? 'Ese rol necesita una clase, y de momento no se puede '
            'asignar desde aquí.'
            : e.message;
      });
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
    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: _saving ? null : () => context.pop()),
        title: const Text('Editar usuario'),
      ),
      body: SafeArea(
        // Regla general: menús de tutor/admin alineados a la izquierda.
        child: Align(
          alignment: Alignment.topLeft,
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
        padding: const EdgeInsets.all(16),
        child: Column(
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
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildUsernameField(),
            const SizedBox(height: 16),
            _buildRoleField(),

            // region Campos que la pantalla aún no tiene
            // TODO: clase (pendiente de aclarar con el backend qué es y cómo
            //  se elige).
            // TODO: foto del usuario (la API admite `foto`, falta decidir
            //  cómo se elige).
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

    return DropdownButtonFormField<UserRole>(
      value: _role,
      decoration: InputDecoration(
        labelText: 'Rol',
        helperText: isSelf ? 'No puedes cambiar tu propio rol.' : null,
      ),
      items: [
        for (final r in UserRole.values)
          DropdownMenuItem(value: r, child: Text(r.label)),
      ],
      onChanged: (_saving || isSelf) ? null : (r) => setState(() => _role = r),
      validator: (r) => r == null ? 'Elige un rol.' : null,
    );
  }

  // Botones de guardar y cancelar (altura mínima de 56 px).
  Widget _buildButtons() {
    return Row(
      children: [
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          child: _saving
              ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
              : const Text('Guardar'),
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