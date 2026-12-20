import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mai/api/api_client.dart';
import 'package:mai/state/session.dart';
import 'package:mai/theme/theme_controller.dart';
import 'package:provider/provider.dart';

/// Cliente falso en memoria para tests de widgets y de Session.
///
/// Registra las llamadas en [calls] y permite inyectar errores por nombre de
/// método en [errors].
class FakeApiClient extends ApiClient {
  final List<String> calls = [];

  /// Errores a lanzar por método (clave = nombre del método).
  final Map<String, Object> errors = {};

  bool tokenPresent = false;
  int _nextClassId = 100;
  int _nextActivityId = 900;

  Map<String, dynamic> loginResponse = {'token': 'fake-token'};
  Map<String, dynamic> meResponse = {
    'id': 'user-1',
    'username': 'usuario',
    'isAdmin': false,
  };

  List<Map<String, dynamic>> users = [];
  Map<String, Map<String, dynamic>> usersById = {};
  List<Map<String, dynamic>> students = [];
  List<Map<String, dynamic>> classes = [];
  Map<int, List> classStudents = {};
  Map<int, List> classProfessors = {};
  Map<int, List> classActivities = {};
  Map<String, List<Map<String, dynamic>>> activitiesByStudent = {};
  Map<String, Map<String, dynamic>> activitiesById = {};
  List<Map<String, dynamic>> plans = [];
  Map<int, Map<String, dynamic>> plansById = {};
  List<Map<String, dynamic>> comedorMenus = [];
  List<String> menuTypes = [];
  List<Map<String, dynamic>> deliveredMenus = [];

  final List<Map<String, dynamic>> createdUsers = [];
  final List<Map<String, dynamic>> updatedUsers = [];
  final List<String> deletedUsers = [];
  final List<Map<String, dynamic>> changedRoles = [];
  final List<Map<String, dynamic>> changedPasswords = [];
  final List<Map<String, dynamic>> assignedStudents = [];
  final List<String> createdClasses = [];
  final List<Map<String, dynamic>> userClassChanges = [];
  final List<Map<String, dynamic>> createdActivities = [];
  final List<Map<String, dynamic>> updatedActivities = [];
  final List<Map<String, dynamic>> completedActivities = [];
  final List<String> deletedActivities = [];
  final List<Map<String, dynamic>> createdClassActivities = [];
  final List<Map<String, dynamic>> updatedClassActivities = [];
  final List<String> deletedClassActivities = [];
  final List<Map<String, dynamic>> createdClass = [];
  final List<Map<String, dynamic>> createdPlans = [];
  final List<Map<String, dynamic>> updatedPlans = [];
  final List<int> deletedPlans = [];
  final List<Map<String, dynamic>> assignedComedorMenus = [];
  final List<String> createdMenuTypes = [];
  final List<Map<String, dynamic>> renamedMenuTypes = [];
  final List<String> deletedMenuTypes = [];
  final List<Map<String, dynamic>> setDeliveredMenus = [];

  void _maybeThrow(String method) {
    final error = errors[method];
    if (error != null) throw error;
  }

  @override
  bool get hasToken => tokenPresent;

  @override
  Future<Map<String, dynamic>> login(String username, String password) async {
    calls.add('login:$username:$password');
    _maybeThrow('login');
    tokenPresent = true;
    return loginResponse;
  }

  @override
  Future<Map<String, dynamic>> me() async {
    calls.add('me');
    _maybeThrow('me');
    return meResponse;
  }

  @override
  Future<void> logout() async {
    calls.add('logout');
    _maybeThrow('logout');
    tokenPresent = false;
  }

  @override
  void clearToken() {
    calls.add('clearToken');
    tokenPresent = false;
  }

  @override
  Future<List<Map<String, dynamic>>> getUsers({
    String? username,
    String? role,
  }) async {
    calls.add('getUsers:username=$username,role=$role');
    _maybeThrow('getUsers');
    Iterable<Map<String, dynamic>> result = users;
    if (username != null) {
      final wanted = username.toLowerCase();
      result = result.where(
        (u) => (u['username']?.toString() ?? '').toLowerCase() == wanted,
      );
    }
    if (role != null) {
      result = result.where((u) => u['role'] == role);
    }
    return result.toList();
  }

  @override
  Future<Map<String, dynamic>> getUser(String id) async {
    calls.add('getUser:$id');
    _maybeThrow('getUser');
    final user = usersById[id] ?? _findIn(users, id);
    if (user != null) return Map<String, dynamic>.from(user);
    throw ApiException('No se ha encontrado lo que buscas.', statusCode: 404);
  }

  Map<String, dynamic>? _findIn(List<Map<String, dynamic>> list, String id) {
    for (final item in list) {
      if (item['id']?.toString() == id) return item;
    }
    return null;
  }

  @override
  Future<void> createUser({
    required String username,
    required String password,
    required String role,
    String? foto,
    Map<String, dynamic>? accessibilityOptions,
  }) async {
    calls.add('createUser:$username:$role');
    createdUsers.add({
      'username': username,
      'password': password,
      'role': role,
      'foto': foto,
      'accessibilityOptions': accessibilityOptions,
    });
    _maybeThrow('createUser');
    final id = 'created-${createdUsers.length}';
    final user = <String, dynamic>{
      'id': id,
      'username': username,
      'role': role,
      'classes': <String>[],
    };
    users.add(user);
    usersById[id] = user;
  }

  @override
  Future<void> changeRole(String id, String role) async {
    calls.add('changeRole:$id:$role');
    changedRoles.add({'id': id, 'role': role});
    _maybeThrow('changeRole');
    final user = usersById[id] ?? _findIn(users, id);
    if (user != null) {
      user['role'] = role;
      user['classes'] = <String>[];
    }
  }

  @override
  Future<void> updateUser(
    String id, {
    String? username,
    String? foto,
    Map<String, dynamic>? accessibilityOptions,
  }) async {
    calls.add('updateUser:$id');
    updatedUsers.add({
      'id': id,
      'username': username,
      'foto': foto,
      'accessibilityOptions': accessibilityOptions,
    });
    _maybeThrow('updateUser');
    final user = usersById[id] ?? _findIn(users, id);
    if (user != null && username != null) user['username'] = username;
  }

  @override
  Future<void> deleteUser(String id) async {
    calls.add('deleteUser:$id');
    deletedUsers.add(id);
    _maybeThrow('deleteUser');
    users.removeWhere((u) => u['id'] == id);
    usersById.remove(id);
  }

  @override
  Future<void> changePassword(
    String id, {
    required String newPassword,
    String? currentPassword,
  }) async {
    calls.add('changePassword:$id');
    changedPasswords.add({
      'id': id,
      'newPassword': newPassword,
      'currentPassword': currentPassword,
    });
    _maybeThrow('changePassword');
  }

  @override
  Future<List<Map<String, dynamic>>> getClasses() async {
    calls.add('getClasses');
    _maybeThrow('getClasses');
    return classes.map((c) => Map<String, dynamic>.from(c)).toList();
  }

  @override
  Future<List> getClassStudents(int classId) async {
    calls.add('getClassStudents:$classId');
    _maybeThrow('getClassStudents');
    return classStudents[classId] ?? const [];
  }

  @override
  Future<List> getClassProfessors(int classId) async {
    calls.add('getClassProfessors:$classId');
    _maybeThrow('getClassProfessors');
    return classProfessors[classId] ?? const [];
  }

  @override
  Future<void> createClass(String nombre) async {
    calls.add('createClass:$nombre');
    createdClasses.add(nombre);
    _maybeThrow('createClass');
    classes.add({'id': _nextClassId++, 'nombre': nombre});
  }

  @override
  Future<void> addUserToClass(String userId, int classId) async {
    calls.add('addUserToClass:$userId:$classId');
    userClassChanges.add({
      'action': 'add',
      'userId': userId,
      'classId': classId,
    });
    _maybeThrow('addUserToClass');
  }

  @override
  Future<void> removeUserFromClass(String userId, int classId) async {
    calls.add('removeUserFromClass:$userId:$classId');
    userClassChanges.add({
      'action': 'remove',
      'userId': userId,
      'classId': classId,
    });
    _maybeThrow('removeUserFromClass');
  }

  @override
  Future<List<Map<String, dynamic>>> getStudents() async {
    calls.add('getStudents');
    _maybeThrow('getStudents');
    return students.map((s) => Map<String, dynamic>.from(s)).toList();
  }

  @override
  Future<void> assignStudent({
    required String studentId,
    required String tutorId,
  }) async {
    calls.add('assignStudent:$studentId:$tutorId');
    assignedStudents.add({'studentId': studentId, 'tutorId': tutorId});
    _maybeThrow('assignStudent');
  }

  @override
  Future<List<Map<String, dynamic>>> getActivities(String studentId) async {
    calls.add('getActivities:$studentId');
    _maybeThrow('getActivities');
    return (activitiesByStudent[studentId] ?? const [])
        .map((a) => Map<String, dynamic>.from(a))
        .toList();
  }

  @override
  Future<Map<String, dynamic>> getActivity(
    String studentId,
    int activityId,
  ) async {
    calls.add('getActivity:$studentId:$activityId');
    _maybeThrow('getActivity');
    final key = '$studentId:$activityId';
    final activity = activitiesById[key] ??
        _findActivity(activitiesByStudent[studentId], activityId);
    if (activity != null) return Map<String, dynamic>.from(activity);
    throw ApiException('No se ha encontrado lo que buscas.', statusCode: 404);
  }

  Map<String, dynamic>? _findActivity(List<Map<String, dynamic>>? list, int id) {
    if (list == null) return null;
    for (final item in list) {
      if ((item['id'] as num?)?.toInt() == id) return item;
    }
    return null;
  }

  @override
  Future<Map<String, dynamic>> createActivity(
    String studentId, {
    required List<int> pictogramas,
    required String start,
    required String end,
    String? description,
    String? tipo,
    int? planId,
    bool includePlanB = false,
  }) async {
    calls.add('createActivity:$studentId');
    createdActivities.add({
      'studentId': studentId,
      'pictogramas': pictogramas,
      'start': start,
      'end': end,
      'description': description,
      'tipo': tipo,
      'planId': planId,
      'includePlanB': includePlanB,
    });
    _maybeThrow('createActivity');
    final id = _nextActivityId++;
    final created = <String, dynamic>{
      'id': id,
      'descripcion': description ?? '',
      'pictogramas': pictogramas,
      'fecha_inicio': start,
      'fecha_fin': end,
      'completa': false,
    };
    (activitiesByStudent[studentId] ??= []).add(created);
    activitiesById['$studentId:$id'] = created;
    return Map<String, dynamic>.from(created);
  }

  @override
  Future<Map<String, dynamic>> updateActivity(
    String studentId,
    int activityId, {
    required List<int> pictogramas,
    required String start,
    required String end,
    String? description,
    int? planId,
    bool includePlanB = false,
  }) async {
    calls.add('updateActivity:$studentId:$activityId');
    updatedActivities.add({
      'studentId': studentId,
      'activityId': activityId,
      'pictogramas': pictogramas,
      'start': start,
      'end': end,
      'description': description,
      'planId': planId,
      'includePlanB': includePlanB,
    });
    _maybeThrow('updateActivity');
    final existing =
        activitiesById['$studentId:$activityId'] ??
        _findActivity(activitiesByStudent[studentId], activityId);
    final updated = <String, dynamic>{
      ...?existing,
      'id': activityId,
      'descripcion': description ?? existing?['descripcion'] ?? '',
      'pictogramas': pictogramas,
      'fecha_inicio': start,
      'fecha_fin': end,
    };
    activitiesById['$studentId:$activityId'] = updated;
    return Map<String, dynamic>.from(updated);
  }

  @override
  Future<Map<String, dynamic>> setActivityCompletion(
    String studentId,
    int activityId, {
    required bool done,
  }) async {
    calls.add('setActivityCompletion:$studentId:$activityId:$done');
    completedActivities.add({
      'studentId': studentId,
      'activityId': activityId,
      'done': done,
    });
    _maybeThrow('setActivityCompletion');
    final existing =
        activitiesById['$studentId:$activityId'] ??
        _findActivity(activitiesByStudent[studentId], activityId);
    final updated = <String, dynamic>{...?existing, 'completa': done};
    activitiesById['$studentId:$activityId'] = updated;
    return Map<String, dynamic>.from(updated);
  }

  @override
  Future<void> deleteActivity(String studentId, int activityId) async {
    calls.add('deleteActivity:$studentId:$activityId');
    deletedActivities.add('$studentId:$activityId');
    _maybeThrow('deleteActivity');
    activitiesByStudent[studentId]?.removeWhere(
      (a) => (a['id'] as num?)?.toInt() == activityId,
    );
    activitiesById.remove('$studentId:$activityId');
  }

  @override
  Future<List> getClassActivities(int classId) async {
    calls.add('getClassActivities:$classId');
    _maybeThrow('getClassActivities');
    return classActivities[classId] ?? const [];
  }

  @override
  Future createClassActivity(
    int classId, {
    required List<int> pictogramas,
    required String start,
    required String end,
    String? description,
  }) async {
    calls.add('createClassActivity:$classId');
    createdClassActivities.add({
      'classId': classId,
      'pictogramas': pictogramas,
      'start': start,
      'end': end,
      'description': description,
    });
    _maybeThrow('createClassActivity');
    final id = _nextActivityId++;
    final created = <String, dynamic>{
      'id': id,
      'descripcion': description ?? '',
      'pictogramas': pictogramas,
      'fecha_inicio': start,
      'fecha_fin': end,
      'completa': false,
    };
    (classActivities[classId] ??= []).add(created);
    return created;
  }

  @override
  Future updateClassActivity(
    int classId,
    int activityId, {
    required List<int> pictogramas,
    required String start,
    required String end,
    String? description,
  }) async {
    calls.add('updateClassActivity:$classId:$activityId');
    updatedClassActivities.add({
      'classId': classId,
      'activityId': activityId,
      'pictogramas': pictogramas,
      'start': start,
      'end': end,
      'description': description,
    });
    _maybeThrow('updateClassActivity');
    return {
      'id': activityId,
      'descripcion': description ?? '',
      'pictogramas': pictogramas,
      'fecha_inicio': start,
      'fecha_fin': end,
    };
  }

  @override
  Future<void> deleteClassActivity(int classId, int activityId) async {
    calls.add('deleteClassActivity:$classId:$activityId');
    deletedClassActivities.add('$classId:$activityId');
    _maybeThrow('deleteClassActivity');
  }

  @override
  Future<List<Map<String, dynamic>>> getPlansB() async {
    calls.add('getPlansB');
    _maybeThrow('getPlansB');
    return plans.map((p) => Map<String, dynamic>.from(p)).toList();
  }

  @override
  Future<Map<String, dynamic>> getPlanB(int id) async {
    calls.add('getPlanB:$id');
    _maybeThrow('getPlanB');
    final plan = plansById[id] ?? _findIn(plans, id.toString());
    if (plan != null) return Map<String, dynamic>.from(plan);
    throw ApiException('No se ha encontrado lo que buscas.', statusCode: 404);
  }

  @override
  Future<Map<String, dynamic>> createPlanB({
    required String nombre,
    required String descripcion,
    required List<int> pictogramas,
  }) async {
    calls.add('createPlanB:$nombre');
    createdPlans.add({
      'nombre': nombre,
      'descripcion': descripcion,
      'pictogramas': pictogramas,
    });
    _maybeThrow('createPlanB');
    final id = 800 + createdPlans.length;
    final plan = <String, dynamic>{
      'id': id,
      'nombre': nombre,
      'descripcion': descripcion,
      'pictogramas': pictogramas,
    };
    plans.add(plan);
    plansById[id] = plan;
    return Map<String, dynamic>.from(plan);
  }

  @override
  Future<Map<String, dynamic>> updatePlanB(
    int id, {
    required String nombre,
    required String descripcion,
    required List<int> pictogramas,
  }) async {
    calls.add('updatePlanB:$id');
    updatedPlans.add({
      'id': id,
      'nombre': nombre,
      'descripcion': descripcion,
      'pictogramas': pictogramas,
    });
    _maybeThrow('updatePlanB');
    final plan = plansById[id] ?? _findIn(plans, id.toString());
    if (plan != null) {
      plan['nombre'] = nombre;
      plan['descripcion'] = descripcion;
      plan['pictogramas'] = pictogramas;
      return Map<String, dynamic>.from(plan);
    }
    return {
      'id': id,
      'nombre': nombre,
      'descripcion': descripcion,
      'pictogramas': pictogramas,
    };
  }

  @override
  Future<void> deletePlanB(int id) async {
    calls.add('deletePlanB:$id');
    deletedPlans.add(id);
    _maybeThrow('deletePlanB');
    plans.removeWhere((p) => (p['id'] as num?)?.toInt() == id);
  }

  @override
  Future<List> getComedorMenus({int? classId}) async {
    calls.add('getComedorMenus:classId=$classId');
    _maybeThrow('getComedorMenus');
    return comedorMenus.map((m) => Map<String, dynamic>.from(m)).toList();
  }

  @override
  Future<void> assignComedorMenu(String studentId, String menuId) async {
    calls.add('assignComedorMenu:$studentId:$menuId');
    assignedComedorMenus.add({'studentId': studentId, 'menuId': menuId});
    _maybeThrow('assignComedorMenu');
  }

  @override
  Future<List> getMenuTypes() async {
    calls.add('getMenuTypes');
    _maybeThrow('getMenuTypes');
    return List<String>.from(menuTypes);
  }

  @override
  Future<void> createMenuType(String id) async {
    calls.add('createMenuType:$id');
    createdMenuTypes.add(id);
    _maybeThrow('createMenuType');
    menuTypes.add(id);
  }

  @override
  Future<void> renameMenuType(String oldId, String newId) async {
    calls.add('renameMenuType:$oldId:$newId');
    renamedMenuTypes.add({'oldId': oldId, 'newId': newId});
    _maybeThrow('renameMenuType');
    final index = menuTypes.indexOf(oldId);
    if (index != -1) menuTypes[index] = newId;
  }

  @override
  Future<void> deleteMenuType(String id) async {
    calls.add('deleteMenuType:$id');
    deletedMenuTypes.add(id);
    _maybeThrow('deleteMenuType');
    menuTypes.remove(id);
  }

  @override
  Future<List> getDeliveredMenus({int? classId}) async {
    calls.add('getDeliveredMenus:classId=$classId');
    _maybeThrow('getDeliveredMenus');
    return deliveredMenus.map((m) => Map<String, dynamic>.from(m)).toList();
  }

  @override
  Future<void> setDeliveredMenu(String studentId, bool delivered) async {
    calls.add('setDeliveredMenu:$studentId:$delivered');
    setDeliveredMenus.add({
      'studentId': studentId,
      'delivered': delivered,
    });
    _maybeThrow('setDeliveredMenu');
  }
}

/// Envuelve una pantalla con los providers que usa la app.
Widget wrapWithProviders(
  Widget child, {
  Session? session,
  ThemeController? theme,
}) {
  final effectiveSession = session ?? Session(FakeApiClient());
  final effectiveTheme = theme ?? ThemeController();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<Session>.value(value: effectiveSession),
      ChangeNotifierProvider<ThemeController>.value(value: effectiveTheme),
    ],
    child: MaterialApp(
      theme: effectiveTheme.theme,
      home: child,
    ),
  );
}

/// Envuelve un router con los providers de la app.
Widget wrapRouterWithProviders(
  GoRouter router, {
  Session? session,
  ThemeController? theme,
}) {
  final effectiveSession = session ?? Session(FakeApiClient());
  final effectiveTheme = theme ?? ThemeController();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<Session>.value(value: effectiveSession),
      ChangeNotifierProvider<ThemeController>.value(value: effectiveTheme),
    ],
    child: MaterialApp.router(
      theme: effectiveTheme.theme,
      routerConfig: router,
    ),
  );
}

Future<void> pumpWithProviders(
  WidgetTester tester,
  Widget child, {
  Session? session,
  ThemeController? theme,
}) async {
  await tester.pumpWidget(
    wrapWithProviders(child, session: session, theme: theme),
  );
  await tester.pump();
}

Future<void> pumpRouterWithProviders(
  WidgetTester tester,
  GoRouter router, {
  Session? session,
  ThemeController? theme,
}) async {
  await tester.pumpWidget(
    wrapRouterWithProviders(router, session: session, theme: theme),
  );
  await tester.pump();
}

/// Crea un usuario JSON completo para las respuestas de la API falsa.
Map<String, dynamic> userJson({
  required String id,
  required String username,
  String role = 'Alumno',
  List<String> classes = const [],
  Map<String, dynamic>? accessibility,
  Map<String, dynamic>? personalization,
  String? foto,
}) {
  return {
    'id': id,
    'username': username,
    'role': role,
    'classes': classes,
    if (accessibility != null) 'opciones_accesibilidad': accessibility,
    if (personalization != null) 'opciones_personalizacion': personalization,
    if (foto != null) 'foto': foto,
  };
}

/// Crea una actividad JSON tal y como la devuelve la API.
Map<String, dynamic> activityJson({
  required int id,
  String descripcion = '',
  List<int> pictogramas = const [],
  String fechaInicio = '2026-11-04T08:00:00',
  String fechaFin = '2026-11-04T09:00:00',
  bool completa = false,
  int? idClase,
  int? planbId,
}) {
  return {
    'id': id,
    'descripcion': descripcion,
    'pictogramas': pictogramas,
    'fecha_inicio': fechaInicio,
    'fecha_fin': fechaFin,
    'completa': completa,
    if (idClase != null) 'id_clase': idClase,
    if (planbId != null) 'planb_id': planbId,
  };
}

/// Inicia una sesión falsa con un usuario y opciones opcionales.
Future<Session> loggedSession(
  FakeApiClient api, {
  required Map<String, dynamic> user,
}) async {
  final id = user['id'] as String;
  api.usersById[id] = user;
  if (!api.users.any((u) => u['id'] == id)) api.users.add(user);
  api.meResponse = {
    'id': id,
    'username': user['username'],
    'isAdmin': user['role'] == 'Admin',
  };
  final session = Session(api);
  await session.login(user['username'] as String, 'pass');
  return session;
}
