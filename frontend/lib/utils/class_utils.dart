import '../models/app_user.dart';
import '../state/session.dart';

// Utilidades para las clases.
//
// La API tiene clases propias (GET /class, con id y nombre) y cada usuario
// trae la lista de NOMBRES de sus clases. Un alumno o profesor puede estar en
// varias. Para asignar o quitar a alguien hace falta el ID de la clase.

// region Agrupar

/// Para comparar nombres de clase sin fijarse en mayúsculas ni espacios
/// ("1A", "1a" y " 1A " son la misma clase).
String classKey(String? name) => (name ?? '').trim().toLowerCase();

/// ¿Está este usuario en la clase `name`?
bool inClass(AppUser user, String? name) {
  final key = classKey(name);
  return key.isNotEmpty && user.classes.any((c) => classKey(c) == key);
}

/// Una clase: su nombre, sus alumnos, sus profesores y, si viene de GET /class,
/// su id.
class SchoolClass {
  /// Identificador de la clase en la API, si existe.
  final int? id;
  /// Nombre visible de la clase.
  final String name;
  /// Alumnos pertenecientes a la clase.
  final List<AppUser> students;
  /// Profesores pertenecientes a la clase.
  final List<AppUser> teachers;

  /// Crea una clase con su nombre, alumnos y, opcionalmente, id y profesores.
  SchoolClass(this.name, this.students, {this.id, List<AppUser>? teachers})
    : teachers = teachers ?? [];
}

/// Agrupa a los alumnos por las clases que traen (sin ids). Sirve para los
/// tutores, que no pueden llamar a GET /class pero sí ven las clases de sus
/// alumnos. Los alumnos sin clase no salen. Ordenadas por nombre.
List<SchoolClass> groupClasses(List<AppUser> students) {
  final byKey = <String, SchoolClass>{};
  for (final s in students) {
    for (final name in s.classes) {
      final key = classKey(name);
      if (key.isEmpty) continue;
      final c = byKey.putIfAbsent(key, () => SchoolClass(name.trim(), []));
      if (!c.students.contains(s)) c.students.add(s);
    }
  }
  return _sorted(byKey.values);
}

/// Construye las clases a partir de GET /class (con id, incluso las que no
/// tienen miembros) y reparte en ellas a los alumnos y profesores.
List<SchoolClass> buildClasses(
  List data,
  List<AppUser> students, [
  List<AppUser> teachers = const [],
]) {
  final byKey = <String, SchoolClass>{
    for (final j in data)
      classKey(j['nombre'] as String): SchoolClass(
        (j['nombre'] as String).trim(),
        [],
        id: (j['id'] as num).toInt(),
        teachers: [],
      ),
  };
  for (final s in students) {
    for (final name in s.classes) {
      final c = byKey[classKey(name)];
      if (c != null && !c.students.contains(s)) c.students.add(s);
    }
  }
  for (final t in teachers) {
    for (final name in t.classes) {
      final c = byKey[classKey(name)];
      if (c != null && !c.teachers.contains(t)) c.teachers.add(t);
    }
  }
  return _sorted(byKey.values);
}

List<SchoolClass> _sorted(Iterable<SchoolClass> classes) =>
    classes.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

// endregion

// region Cargar usuarios

/// Todos los alumnos que puede ver quien ha entrado:
///  - un tutor (profesor o familiar): los suyos, con GET /alum;
///  - la administradora: todos, con GET /users filtrando por rol Alumno.
/// Salen ordenados por nombre de usuario.
Future<List<AppUser>> loadAllStudents(Session session) async {
  final api = session.api;
  final data = session.isTutor
      ? await api.getStudents()
      : await api.getUsers(role: UserRole.student.apiName);

  final students =
      data
          .map(AppUser.fromJson)
          .where((u) => u.role == UserRole.student)
          .toList()
        ..sort(
          (a, b) =>
              a.username.toLowerCase().compareTo(b.username.toLowerCase()),
        );
  return students;
}

/// Todos los profesores (solo disponible para el admin con GET /users).
/// Salen ordenados por nombre de usuario.
Future<List<AppUser>> loadAllTeachers(Session session) async {
  final data = await session.api.getUsers(role: UserRole.teacher.apiName);
  final teachers =
      data
          .map(AppUser.fromJson)
          .where((u) => u.role == UserRole.teacher)
          .toList()
        ..sort(
          (a, b) =>
              a.username.toLowerCase().compareTo(b.username.toLowerCase()),
        );
  return teachers;
}

// endregion

// region Peticiones en lote

/// Un elemento que ha fallado en un lote, con su error.
class BatchFailure<T> {
  /// Elemento del lote que falló.
  final T item;
  /// Error capturado al procesar el elemento.
  final Object error;

  /// Crea el fallo asociado a un elemento.
  const BatchFailure(this.item, this.error);
}

/// Resultado de un lote: los que han ido bien y los que han fallado.
class BatchResult<T> {
  /// Elementos procesados correctamente.
  final List<T> ok;
  /// Elementos que fallaron con su error.
  final List<BatchFailure<T>> failed;

  /// Crea el resultado de un lote.
  const BatchResult(this.ok, this.failed);
}

/// Ejecuta `task` para cada elemento, de `limit` en `limit` a la vez (para no
/// lanzar 30 peticiones de golpe). Si una falla, las demás siguen: al final
/// se devuelve quién ha ido bien y quién no, para poder reintentar solo a los
/// que fallaron.
Future<BatchResult<T>> runBatch<T>(
  List<T> items,
  Future<void> Function(T item) task, {
  int limit = 5,
}) async {
  final ok = <T>[];
  final failed = <BatchFailure<T>>[];

  for (var i = 0; i < items.length; i += limit) {
    final chunk = items.skip(i).take(limit).toList();
    await Future.wait(
      chunk.map((item) async {
        try {
          await task(item);
          ok.add(item);
        } catch (e) {
          failed.add(BatchFailure<T>(item, e));
        }
      }),
    );
  }
  return BatchResult<T>(ok, failed);
}

// endregion
