import '../models/app_user.dart';
import '../state/session.dart';

// Utilidades para las clases.
//
// La API NO tiene clases como tal: solo guarda un texto opcional `class` en
// cada usuario. Aquí una "clase" es el conjunto de alumnos que comparten ese
// texto. Por eso una clase solo existe mientras tenga algún alumno.
// Si algún día el backend añade endpoints de clases, solo habrá que tocar
// este archivo y api_client.dart.

// region Agrupar

// Para comparar nombres de clase sin fijarse en mayúsculas ni espacios
// ("1A", "1a" y " 1A " son la misma clase).
String classKey(String? name) => (name ?? '').trim().toLowerCase();

// Una clase: su nombre (tal y como lo escribió el primero) y sus alumnos.
class SchoolClass {
  final String name;
  final List<AppUser> students;

  SchoolClass(this.name, this.students);
}

// Agrupa a los alumnos por clase. Los alumnos sin clase no salen. Las
// clases salen ordenadas por nombre.
List<SchoolClass> groupClasses(List<AppUser> students) {
  final byKey = <String, SchoolClass>{};
  for (final s in students) {
    final key = classKey(s.className);
    if (key.isEmpty) continue;
    byKey.putIfAbsent(key, () => SchoolClass(s.className!.trim(), [])).students
        .add(s);
  }
  final list = byKey.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return list;
}

// endregion

// region Cargar alumnos

// Todos los alumnos que puede ver quien ha entrado:
//  - un tutor (profesor o familiar): los suyos, con GET /alum;
//  - la administradora: todos, con GET /users filtrando por rol Alumno.
// Salen ordenados por nombre de usuario.
Future<List<AppUser>> loadAllStudents(Session session) async {
  final api = session.api;
  final data = session.isTutor
      ? await api.getStudents()
      : await api.getUsers(role: UserRole.student.apiName);

  final students = data
      .map(AppUser.fromJson)
      .where((u) => u.role == UserRole.student)
      .toList()
    ..sort(
          (a, b) => a.username.toLowerCase().compareTo(b.username.toLowerCase()),
    );
  return students;
}

// endregion

// region Peticiones en lote

// Un elemento que ha fallado en un lote, con su error.
class BatchFailure<T> {
  final T item;
  final Object error;

  const BatchFailure(this.item, this.error);
}

// Resultado de un lote: los que han ido bien y los que han fallado.
class BatchResult<T> {
  final List<T> ok;
  final List<BatchFailure<T>> failed;

  const BatchResult(this.ok, this.failed);
}

// Ejecuta `task` para cada elemento, de `limit` en `limit` a la vez (para no
// lanzar 30 peticiones de golpe). Si una falla, las demás siguen: al final
// se devuelve quién ha ido bien y quién no, para poder reintentar solo a los
// que fallaron.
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
