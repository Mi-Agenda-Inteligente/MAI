import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/accessibility_personalization_options.dart';

// region Errores

/// Error con un mensaje ya listo para mostrar al usuario.
class ApiException implements Exception {
  /// Texto amable que se puede enseñar tal cual en pantalla.
  final String message;

  /// Código HTTP de la respuesta (null si no llegó a haber respuesta).
  final int? statusCode;

  /// Crea la excepción con el mensaje visible y, si se conoce, el código HTTP.
  ApiException(this.message, {this.statusCode});

  /// La sesión ya no vale (token caducado o inválido).
  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

// endregion

/// Cliente HTTP de la API de MAI. Mantiene el token en memoria y traduce las respuestas a mapas JSON.
class ApiClient {
  // region Configuración

  // Emulador Android: http://10.0.2.2:3000
  // Móvil físico: http://IP-DE-TU-PC:3000
  // Escritorio, iOS simulator y web: http://localhost:3000

  /// URL base del backend usada por la aplicación.
  static const baseUrl = 'http://localhost:3000';
  //static const baseUrl = 'http://192.168.1.128:3000';

  /// Cliente HTTP usado para todas las peticiones. Se puede inyectar en tests.
  final http.Client _client;

  /// Crea un cliente HTTP; permite inyectar un `http.Client` en pruebas.
  ApiClient({http.Client? client}) : _client = client ?? http.Client();

  /// Token de la sesión actual. Solo vive en memoria: al cerrar la app se pierde.
  String? _token;

  /// Indica si hay un token guardado.
  bool get hasToken => _token != null;

  /// Cabeceras comunes. Si hay token, se envía como Bearer en cada petición.
  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  // endregion

  // region Autenticación

  /// POST /auth/login. Guarda el token y devuelve la respuesta.
  Future<Map<String, dynamic>> login(String username, String password) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: _headers,
        body: jsonEncode({'username': username, 'password': password}),
      ),
    );

    // Login correcto: guardamos el token para las siguientes peticiones.
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      _token = data['token'] as String?;
      return data;
    }
    // Credenciales incorrectas.
    if (res.statusCode == 401) {
      throw ApiException(
        'Revisa tu usuario y tu contraseña e inténtalo otra vez.',
        statusCode: 401,
      );
    }
    throw _genericError(res);
  }

  /// GET /auth/me -> { id, username, isAdmin }
  Future<Map<String, dynamic>> me() => _getJson('/auth/me');

  /// POST /auth/logout. Limpia el token aunque falle la llamada.
  Future<void> logout() async {
    try {
      await _send(
        () =>
            _client.post(Uri.parse('$baseUrl/auth/logout'), headers: _headers),
      );
    } on ApiException {
      // Si no hay conexión, igualmente cerramos la sesión en la app.
    } finally {
      _token = null;
    }
  }

  /// Borra el token sin avisar a la API (por ejemplo, si el login falla a medias).
  void clearToken() => _token = null;

  // endregion

  // region Usuarios

  /// GET /users. Filtros opcionales por nombre de usuario y rol.
  /// `role` debe ser 'Admin', 'Alumno', 'Profesor' o 'Familiar'.
  /// Cada usuario trae `classes`: la lista con los NOMBRES de sus clases.
  Future<List<Map<String, dynamic>>> getUsers({
    String? username,
    String? role,
  }) async {
    // Solo añadimos a la URL los filtros que realmente se hayan rellenado.
    final params = {
      if (username != null && username.isNotEmpty) 'username': username,
      if (role != null) 'role': role,
    };
    final uri = Uri.parse('$baseUrl/users')
        .replace(queryParameters: params.isEmpty ? null : params);

    final res = await _send(() => _client.get(uri, headers: _headers));
    _check(res);
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  /// GET /users/{id} -> { id, username, role, classes (lista de nombres),
  /// foto (base64), opciones_accesibilidad y opciones_personalizacion (solo
  /// alumnos) }
  Future<Map<String, dynamic>> getUser(String id) => _getJson('/users/$id');

  /// POST /users. Crea un usuario.
  /// - `accessibilityOptions`: solo para alumnos. Es el mapa con TODAS las
  ///   opciones (accesibilidad y personalización); se reparte en
  ///   `opciones_accesibilidad` y `opciones_personalizacion` (ver
  ///   `_optionsFields`).
  /// - `foto`: imagen en base64.
  /// Las clases no se envían al crear: se asignan después con
  /// addUserToClass.
  Future<void> createUser({
    required String username,
    required String password,
    required String role,
    String? foto,
    Map<String, dynamic>? accessibilityOptions,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/users'),
        headers: _headers,
        body: jsonEncode({
          'username': username,
          'password': password,
          'role': role,
          // Los campos opcionales solo se envían si tienen valor.
          if (foto != null) 'foto': foto,
          ..._optionsFields(accessibilityOptions),
        }),
      ),
    );
    // 409: el nombre de usuario ya está registrado.
    if (res.statusCode == 409) {
      throw ApiException(
        'Ya existe un usuario con ese nombre.',
        statusCode: 409,
      );
    }
    // 400: el nombre o la contraseña no son válidos.
    if (res.statusCode == 400) {
      throw ApiException(
        'El nombre o la contraseña no son válidos. Revísalos.',
        statusCode: 400,
      );
    }
    _check(res);
  }

  /// POST /users/{id}/role. Cambia el rol de un usuario. Ojo: la API borra
  /// las clases que tuviera con el rol anterior y no le asigna ninguna.
  Future<void> changeRole(String id, String role) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/users/$id/role'),
        headers: _headers,
        body: jsonEncode({'role': role}),
      ),
    );
    // 409: la API no deja quitar al último administrador.
    if (res.statusCode == 409) {
      throw ApiException(
        'No se puede cambiar el rol del último administrador.',
        statusCode: 409,
      );
    }
    _check(res);
  }

  /// POST /users/{id}. Modifica nombre, foto u opciones del alumno (solo lo
  /// que envíes). `foto` va en base64. Las clases NO se cambian aquí: ver
  /// addUserToClass y removeUserFromClass.
  /// `accessibilityOptions` es el mapa con TODAS las opciones (accesibilidad y
  /// personalización); se reparte en `opciones_accesibilidad` y
  /// `opciones_personalizacion` (ver `_optionsFields`) y solo tiene sentido si
  /// el usuario ya es alumno.
  Future<void> updateUser(
    String id, {
    String? username,
    String? foto,
    Map<String, dynamic>? accessibilityOptions,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/users/$id'),
        headers: _headers,
        body: jsonEncode({
          if (username != null) 'username': username,
          if (foto != null) 'foto': foto,
          ..._optionsFields(accessibilityOptions),
        }),
      ),
    );
    _check(res);
  }

  /// DELETE /users/{id}. Elimina la cuenta de un usuario (solo la
  /// administradora). Responde 204, sin cuerpo. El usuario desaparece y su
  /// sesión deja de valer. 409: la API no deja eliminar al último
  /// administrador. 404: el usuario ya no existe.
  Future<void> deleteUser(String id) async {
    final res = await _send(
      () => _client.delete(Uri.parse('$baseUrl/users/$id'), headers: _headers),
    );
    if (res.statusCode == 409) {
      throw ApiException(
        'No se puede eliminar al último administrador.',
        statusCode: 409,
      );
    }
    if (res.statusCode == 404) {
      throw ApiException('Ese usuario ya no existe.', statusCode: 404);
    }
    _check(res);
  }

  /// POST /users/{id}/password. `currentPassword` solo si la API lo pide.
  Future<void> changePassword(
    String id, {
    required String newPassword,
    String? currentPassword,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/users/$id/password'),
        headers: _headers,
        body: jsonEncode({
          'new_password': newPassword,
          if (currentPassword != null) 'current_password': currentPassword,
        }),
      ),
    );
    // 400: normalmente, la contraseña actual no coincide.
    if (res.statusCode == 400) {
      throw ApiException(
        'No se ha podido cambiar la contraseña. Revisa la contraseña actual.',
        statusCode: 400,
      );
    }
    _check(res);
  }

  // endregion

  // region Clases

  /// GET /class -> `[{ id, nombre }]`. Todas las clases, tengan alumnos o no.
  Future<List<Map<String, dynamic>>> getClasses() async {
    final res = await _send(
      () => _client.get(Uri.parse('$baseUrl/class'), headers: _headers),
    );
    _check(res);
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  /// GET /class/{id}/alum -> `[{ id, username }]`. Alumnos asignados a la clase.
  Future<List> getClassStudents(int classId) async {
    final res = await _send(
      () => _client.get(
        Uri.parse('$baseUrl/class/$classId/alum'),
        headers: _headers,
      ),
    );
    _check(res);
    return jsonDecode(res.body) as List;
  }

  /// GET /class/{id}/prof -> `[{ id, username }]`. Profesores asignados a la clase.
  Future<List> getClassProfessors(int classId) async {
    final res = await _send(
      () => _client.get(
        Uri.parse('$baseUrl/class/$classId/prof'),
        headers: _headers,
      ),
    );
    _check(res);
    return jsonDecode(res.body) as List;
  }

  /// POST /class. Crea una clase y devuelve { id, nombre } (201).
  /// POST /class. Crea una clase (201). No se lee la respuesta: el id se
  /// obtiene después recargando GET /class.
  Future<void> createClass(String nombre) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/class'),
        headers: _headers,
        body: jsonEncode({'nombre': nombre}),
      ),
    );
    // 409: ya hay una clase con ese nombre.
    if (res.statusCode == 409) {
      throw ApiException(
        'Ya existe una clase con ese nombre.',
        statusCode: 409,
      );
    }
    // 400: el nombre no es válido.
    if (res.statusCode == 400) {
      throw ApiException(
        'El nombre de la clase no es válido. Revísalo.',
        statusCode: 400,
      );
    }
    _check(res);
  }

  /// POST /users/{userId}/classes/{classId}. Añade un usuario a una clase.
  /// Solo la administradora puede hacerlo (403 si no).
  Future<void> addUserToClass(String userId, int classId) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/users/$userId/classes/$classId'),
        headers: _headers,
      ),
    );
    _checkClassMembership(res);
  }

  /// DELETE /users/{userId}/classes/{classId}. Quita a un usuario de una clase.
  Future<void> removeUserFromClass(String userId, int classId) async {
    final res = await _send(
      () => _client.delete(
        Uri.parse('$baseUrl/users/$userId/classes/$classId'),
        headers: _headers,
      ),
    );
    _checkClassMembership(res);
  }

  /// Errores propios de añadir o quitar a alguien de una clase.
  void _checkClassMembership(http.Response res) {
    // 422: la API no admite esa relación (por ejemplo, por el rol del usuario).
    if (res.statusCode == 422) {
      throw ApiException(
        'Ese usuario no se puede añadir a esa clase.',
        statusCode: 422,
      );
    }
    _check(res);
  }

  // endregion

  // region Alumnos

  /// GET /alum. Alumnos del tutor que ha iniciado sesión (mismo formato que
  /// GET /users). Da 403 si quien pregunta no es tutor.
  Future<List<Map<String, dynamic>>> getStudents() async {
    final res = await _send(
      () => _client.get(Uri.parse('$baseUrl/alum'), headers: _headers),
    );
    _check(res);
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  /// POST /alum. Asigna un alumno a un tutor (HU-43).
  /// Solo la administradora puede asignar a otro tutor (403 si no).
  Future<void> assignStudent({
    required String studentId,
    required String tutorId,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/alum'),
        headers: _headers,
        body: jsonEncode({'student_id': studentId, 'tutor_id': tutorId}),
      ),
    );
    // 404: el tutor o el alumno no existe.
    if (res.statusCode == 404) {
      throw ApiException(
        'No se ha encontrado al alumno o al tutor.',
        statusCode: 404,
      );
    }
    _check(res);
  }

  /// GET /alum/{studentId}/tutores. Todos los tutores (profesores y
  /// familiares) que tiene asignados un alumno, con el mismo formato que
  /// GET /users: `[{ id, username, role, ... }]`.
  Future<List<Map<String, dynamic>>> getStudentTutors(String studentId) async {
    final res = await _send(
      () => _client.get(
        Uri.parse('$baseUrl/alum/$studentId/tutores'),
        headers: _headers,
      ),
    );
    // 404: el alumno no existe.
    if (res.statusCode == 404) {
      throw ApiException('No se ha encontrado al alumno.', statusCode: 404);
    }
    _check(res);
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  // endregion

  // region Actividades

  // Formato que se envía a la API: fecha y hora juntas en ISO, sin zona
  // horaria ("2026-11-04T08:30:00"). Si cambia, solo hay que tocar estos
  // métodos.

  /// Fecha y hora para ENVIAR a la API, juntas: "2026-11-04T08:30:00".
  static String formatApiDateTime(DateTime date, int hour, int minute) {
    final y = date.year.toString().padLeft(4, '0');
    final mo = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final h = hour.toString().padLeft(2, '0');
    final mi = minute.toString().padLeft(2, '0');
    return '$y-$mo-${d}T$h:$mi:00';
  }

  /// Fecha para MOSTRAR en pantalla: "04/11/26" (DD/MM/AA).
  static String formatDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final y = (date.year % 100).toString().padLeft(2, '0');
    return '$d/$m/$y';
  }

  /// Hora como la espera la API: "08:30".
  static String formatTime(int hour, int minute) {
    return '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}';
  }

  /// GET /alum/{id}/act. Actividades de un alumno.
  Future<List<Map<String, dynamic>>> getActivities(String studentId) async {
    final res = await _send(
      () => _client.get(
        Uri.parse('$baseUrl/alum/$studentId/act'),
        headers: _headers,
      ),
    );
    _check(res);
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  /// GET /alum/{id}/act/{idAct} -> { id, fecha_inicio, fecha_fin,
  /// descripcion, pictogramas, completa } (las fechas llevan también la hora)
  Future<Map<String, dynamic>> getActivity(String studentId, int activityId) {
    return _getJson('/alum/$studentId/act/$activityId');
  }

  /// POST /alum/{id}/act. Crea una actividad (HU-31 y HU-25) y devuelve la
  /// actividad creada (201). `start` y `end` son fecha y hora juntas, ya con
  /// el formato de la API (ver formatApiDateTime). `pictogramas` son ids de
  /// ARASAAC.
  Future<Map<String, dynamic>> createActivity(
    String studentId, {
    required List<int> pictogramas,
    required String start,
    required String end,
    String? description,
    String? tipo, // <-- AÑADIR ESTA LÍNEA
    // Plan B de la actividad. Solo se envía si `includePlanB` es true
    // (formulario del tutor); `planId` null quita el plan B.
    int? planId,
    bool includePlanB = false,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/alum/$studentId/act'),
        headers: _headers,
        body: jsonEncode(
          _activityBody(
            pictogramas,
            start,
            end,
            description,
            tipo: tipo,
            planId: planId,
            includePlanB: includePlanB,
          ),
        ),
      ),
    );
    _check(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// POST /alum/{id}/act/{idAct}. Modifica una actividad y devuelve la
  /// actividad ya actualizada.
  Future<Map<String, dynamic>> updateActivity(
    String studentId,
    int activityId, {
    required List<int> pictogramas,
    required String start,
    required String end,
    String? description,
    // Ver createActivity.
    int? planId,
    bool includePlanB = false,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/alum/$studentId/act/$activityId'),
        headers: _headers,
        body: jsonEncode(
          _activityBody(
            pictogramas,
            start,
            end,
            description,
            planId: planId,
            includePlanB: includePlanB,
          ),
        ),
      ),
    );
    _check(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// POST /alum/{id}/act/{idAct}/completa. Marca una actividad como hecha
  /// (`done: true`) o como pendiente (`false`) y devuelve la actividad ya
  /// actualizada (HU-23). Puede hacerlo el propio alumno (aunque no tenga
  /// activada la independencia) o sus tutores.
  Future<Map<String, dynamic>> setActivityCompletion(
    String studentId,
    int activityId, {
    required bool done,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/alum/$studentId/act/$activityId/completa'),
        headers: _headers,
        body: jsonEncode({'completa': done}),
      ),
    );
    _check(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// DELETE /alum/{id}/act/{idAct}. Borra una actividad. Responde 204, sin
  /// cuerpo, así que no hay nada que leer: solo se comprueba que no falle.
  Future<void> deleteActivity(String studentId, int activityId) async {
    final res = await _send(
      () => _client.delete(
        Uri.parse('$baseUrl/alum/$studentId/act/$activityId'),
        headers: _headers,
      ),
    );
    _check(res);
  }

  /// Cuerpo común de crear y modificar (ActivityRequest). Los nombres de los
  /// campos son los de la API.
  Map<String, dynamic> _activityBody(
    List<int> pictogramas,
    String start,
    String end,
    String? description, {
    String? tipo, // <-- AÑADIR ESTA LÍNEA
    int? planId,
    bool includePlanB = false,
  }) {
    final normalizedTipo = tipo?.trim().toLowerCase(); // <-- AÑADIR ESTA LÍNEA
    return {
      // Se envía siempre, aunque esté vacía, para que al editar se puedan
      // quitar todos los pictogramas.
      'pictogramas': pictogramas,
      // Fecha y hora juntas: "2026-11-03T10:00:00".
      'fecha_inicio': start,
      'fecha_fin': end,
      // La descripción es opcional: solo se envía si tiene texto.
      if (description != null && description.isNotEmpty)
        'descripcion': description,
      if (normalizedTipo != null && normalizedTipo.isNotEmpty) // <-- AÑADIR
        'tipo': normalizedTipo, // <-- AÑADIR
      // Plan B (planb_id): si no se envía, la API conserva el que tenía.
      // Con null explícito se quita.
      if (includePlanB) 'planb_id': planId,
    };
  }

  /// GET /class/{id}/act. Actividades asignadas a una clase.
  Future<List> getClassActivities(int classId) async {
    final res = await _send(
      () => _client.get(
        Uri.parse('$baseUrl/class/$classId/act'),
        headers: _headers,
      ),
    );
    _check(res);
    return jsonDecode(res.body) as List;
  }

  /// POST /class/{id}/act. Crea una actividad para toda la clase.
  Future createClassActivity(
    int classId, {
    required List<int> pictogramas,
    required String start,
    required String end,
    String? description,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/class/$classId/act'),
        headers: _headers,
        body: jsonEncode(_activityBody(pictogramas, start, end, description)),
      ),
    );
    _check(res);
    return jsonDecode(res.body) as Map;
  }

  /// POST /class/{id}/act/{idAct}. Modifica una actividad de la clase.
  Future updateClassActivity(
    int classId,
    int activityId, {
    required List<int> pictogramas,
    required String start,
    required String end,
    String? description,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/class/$classId/act/$activityId'),
        headers: _headers,
        body: jsonEncode(_activityBody(pictogramas, start, end, description)),
      ),
    );
    _check(res);
    return jsonDecode(res.body) as Map;
  }

  /// DELETE /class/{id}/act/{idAct}. Elimina una actividad de la clase.
  Future<void> deleteClassActivity(int classId, int activityId) async {
    final res = await _send(
      () => _client.delete(
        Uri.parse('$baseUrl/class/$classId/act/$activityId'),
        headers: _headers,
      ),
    );
    _check(res);
  }

  // endregion

  // region Planes B

  /// GET /act/planb -> `[{ id, nombre, descripcion, pictogramas }]`. Solo los
  /// planes B del tutor que ha iniciado sesión.
  Future<List<Map<String, dynamic>>> getPlansB() async {
    final res = await _send(
      () => _client.get(Uri.parse('$baseUrl/act/planb'), headers: _headers),
    );
    _check(res);
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  /// GET /act/planb/{id}. Un plan B concreto: lo puede pedir cualquier usuario
  /// registrado (el alumno lo abre desde una actividad).
  Future<Map<String, dynamic>> getPlanB(int id) {
    return _getJson('/act/planb/$id');
  }

  /// POST /act/planb. Crea un plan B (201) y devuelve el plan creado.
  /// `pictogramas` son ids de ARASAAC, en orden. La API exige siempre
  /// `descripcion` (puede ir vacía).
  Future<Map<String, dynamic>> createPlanB({
    required String nombre,
    required String descripcion,
    required List<int> pictogramas,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/act/planb'),
        headers: _headers,
        body: jsonEncode(_planBBody(nombre, descripcion, pictogramas)),
      ),
    );
    _checkPlanB(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// POST /act/planb/{id}. Modifica un plan B propio y devuelve el plan ya
  /// actualizado.
  Future<Map<String, dynamic>> updatePlanB(
    int id, {
    required String nombre,
    required String descripcion,
    required List<int> pictogramas,
  }) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/act/planb/$id'),
        headers: _headers,
        body: jsonEncode(_planBBody(nombre, descripcion, pictogramas)),
      ),
    );
    _checkPlanB(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// DELETE /act/planb/{id}. Elimina un plan B propio (204, sin cuerpo). Las
  /// actividades que lo usaban se conservan, pero sin plan B.
  Future<void> deletePlanB(int id) async {
    final res = await _send(
      () => _client.delete(
        Uri.parse('$baseUrl/act/planb/$id'),
        headers: _headers,
      ),
    );
    _check(res);
  }

  /// Cuerpo común de crear y modificar (PlanBRequest).
  Map<String, dynamic> _planBBody(
    String nombre,
    String descripcion,
    List<int> pictogramas,
  ) {
    return {
      'nombre': nombre.trim(),
      'descripcion': descripcion.trim(),
      'pictogramas': pictogramas,
    };
  }

  /// Errores propios de crear o modificar un plan B.
  void _checkPlanB(http.Response res) {
    // 400: el nombre está vacío.
    if (res.statusCode == 400) {
      throw ApiException(
        'El nombre del plan B no puede estar vacío.',
        statusCode: 400,
      );
    }
    _check(res);
  }

  // endregion

  // region Comedor

  /// GET /act/comedor?clase={classId} -> `[{ id_alum, id_menu, alias }]`
  Future<List> getComedorMenus({int? classId}) async {
    final uri = Uri.parse(
      '$baseUrl/act/comedor',
    ).replace(queryParameters: classId != null ? {'clase': '$classId'} : null);
    final res = await _send(() => _client.get(uri, headers: _headers));
    _check(res);
    return jsonDecode(res.body) as List;
  }

  /// POST /act/comedor/{id_alum} -> asigna o actualiza el tipo de menú.
  Future<void> assignComedorMenu(String studentId, String menuId) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/act/comedor/${Uri.encodeComponent(studentId)}'),
        headers: _headers,
        body: jsonEncode({'id_menu': menuId.trim()}),
      ),
    );
    _check(res);
  }

  // endregion

  // region Tipos de menú

  /// GET /act/menu/types -> `[{ id }]`
  Future<List> getMenuTypes() async {
    final res = await _send(
      () =>
          _client.get(Uri.parse('$baseUrl/act/menu/types'), headers: _headers),
    );
    _check(res);
    final list = jsonDecode(res.body) as List;
    return list
        .whereType()
        .map((e) => (e['id']?.toString() ?? '').trim())
        .where((id) => id.isNotEmpty)
        .toList();
  }

  /// POST /act/menu/types -> crea un tipo de menú con identificador [id].
  Future<void> createMenuType(String id) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/act/menu/types'),
        headers: _headers,
        body: jsonEncode({'id': id.trim()}),
      ),
    );
    if (res.statusCode == 400) {
      throw ApiException(
        'El nombre del tipo de menú no puede estar vacío.',
        statusCode: 400,
      );
    }
    if (res.statusCode == 409) {
      throw ApiException(
        'Ya existe un tipo de menú con ese nombre.',
        statusCode: 409,
      );
    }
    _check(res);
  }

  /// POST /act/menu/types/{id} -> renombra un tipo de menú.
  Future<void> renameMenuType(String oldId, String newId) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/act/menu/types/${Uri.encodeComponent(oldId)}'),
        headers: _headers,
        body: jsonEncode({'id': newId.trim()}),
      ),
    );
    if (res.statusCode == 400) {
      throw ApiException(
        'El nombre del tipo de menú no puede estar vacío.',
        statusCode: 400,
      );
    }
    if (res.statusCode == 409) {
      throw ApiException(
        'Ya existe un tipo de menú con ese nombre.',
        statusCode: 409,
      );
    }
    _check(res);
  }

  /// DELETE /act/menu/types/{id} -> elimina un tipo de menú si no está en uso.
  Future<void> deleteMenuType(String id) async {
    final res = await _send(
      () => _client.delete(
        Uri.parse('$baseUrl/act/menu/types/${Uri.encodeComponent(id)}'),
        headers: _headers,
      ),
    );
    if (res.statusCode == 409) {
      throw ApiException(
        'No se puede eliminar porque hay alumnos con este tipo de menú asignado.',
        statusCode: 409,
      );
    }
    _check(res);
  }

  // endregion

  // region Reparto de menús

  /// GET /act/menu?clase={classId} -> `[{ id_alum, alias, entregado }]`
  Future<List> getDeliveredMenus({int? classId}) async {
    final uri = Uri.parse(
      '$baseUrl/act/menu',
    ).replace(queryParameters: classId != null ? {'clase': '$classId'} : null);
    final res = await _send(() => _client.get(uri, headers: _headers));
    _check(res);
    return jsonDecode(res.body) as List;
  }

  /// POST /act/menu/{id_alum} -> guarda si el menú está entregado o no.
  Future<void> setDeliveredMenu(String studentId, bool delivered) async {
    final res = await _send(
      () => _client.post(
        Uri.parse('$baseUrl/act/menu/${Uri.encodeComponent(studentId)}'),
        headers: _headers,
        body: jsonEncode({'entregado': delivered}),
      ),
    );
    _check(res);
  }

  // endregion

  // region Utilidades internas

  /// Campos del cuerpo con las opciones del alumno. Reparte el mapa con todas
  /// las opciones en los dos objetos de la API: `opciones_accesibilidad` y
  /// `opciones_personalizacion`. Un objeto vacío no se envía. Si `options` es
  /// null, no se añade ninguno.
  Map<String, dynamic> _optionsFields(Map<String, dynamic>? options) {
    if (options == null) return const {};
    final parts = splitOptionsForApi(options);
    return {
      if (parts.accessibility.isNotEmpty)
        'opciones_accesibilidad': parts.accessibility,
      if (parts.personalization.isNotEmpty)
        'opciones_personalizacion': parts.personalization,
    };
  }

  /// GET que devuelve un objeto JSON. Lo usan los métodos de una sola consulta.
  Future<Map<String, dynamic>> _getJson(String path) async {
    final res = await _send(
      () => _client.get(Uri.parse('$baseUrl$path'), headers: _headers),
    );
    _check(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// Comprueba el código de respuesta y lanza un ApiException si no es 2xx.
  void _check(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    // El detalle técnico va a la consola, no al usuario.
    debugPrint(
      'Error ${res.statusCode} en ${res.request?.method} '
      '${res.request?.url}: ${res.body}',
    );
    if (res.statusCode == 401) {
      throw ApiException(
        'Tu sesión ha caducado. Vuelve a entrar.',
        statusCode: 401,
      );
    }
    if (res.statusCode == 403) {
      throw ApiException('No tienes permiso para hacer esto.', statusCode: 403);
    }
    if (res.statusCode == 404) {
      throw ApiException('No se ha encontrado lo que buscas.', statusCode: 404);
    }
    throw _genericError(res);
  }

  /// Error genérico: el detalle técnico va a la consola, no al usuario.
  ApiException _genericError(http.Response res) {
    debugPrint(
      'Error ${res.statusCode} en ${res.request?.method} ${res.request?.url}: ${res.body}',
    );
    return ApiException(
      'Algo no ha ido bien. Inténtalo de nuevo en un momento.',
      statusCode: res.statusCode,
    );
  }

  /// Ejecuta una petición con tiempo máximo de 10 s y traduce los fallos de red.
  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw ApiException('La conexión está tardando mucho. Prueba otra vez.');
    } catch (e) {
      debugPrint('Error de red: $e');
      throw ApiException(
        'No he podido conectar. Comprueba tu conexión a internet.',
      );
    }
  }

  // endregion
}