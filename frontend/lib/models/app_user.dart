/// Roles que existen en la API. Cada uno guarda dos textos:
///  - apiName: cómo lo escribe la API ("Alumno")
///  - label: cómo se muestra en pantalla ("Alumno", "Administradora"...)
enum UserRole {
  /// Administración del sistema.
  admin('Admin', 'Administradora'),
  /// Alumno.
  student('Alumno', 'Alumno'),
  /// Profesor.
  teacher('Profesor', 'Profesor'),
  /// Familiar o tutor familiar.
  family('Familiar', 'Familiar');

  /// Texto que usa la API.
  final String apiName;

  /// Texto que se muestra en pantalla.
  final String label;

  const UserRole(this.apiName, this.label);

  /// Convierte el texto de la API en un rol de la app.
  /// Si llega un valor desconocido, usa "alumno" para no romper nada.
  static UserRole fromApi(String value) {
    return UserRole.values.firstWhere(
      (r) => r.apiName == value,
      orElse: () => UserRole.student,
    );
  }

  /// Un tutor es un profesor o un familiar.
  bool get isTutor => this == teacher || this == family;
}

/// Un usuario tal y como lo devuelve GET /users.
class AppUser {
  /// UUID del usuario generado por la API.
  final String id; // UUID que genera la API
  /// Nombre de usuario (la API no tiene campo de nombre).
  final String username; // Nombre de usuario (la API no tiene "nombre")
  /// Rol del usuario en la aplicación.
  final UserRole role; // Admin, Alumno, Profesor o Familiar

  /// Nombres de las clases del usuario (la API las devuelve en `classes`).
  /// Puede estar en varias; vacía = sin clase.
  final List<String> classes;

  /// Crea un usuario con sus datos básicos y clases opcionales.
  const AppUser({
    required this.id,
    required this.username,
    required this.role,
    this.classes = const [],
  });

  /// Crea un AppUser a partir del JSON que manda la API.
  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      username: json['username'] as String,
      role: UserRole.fromApi(json['role'] as String),
      classes: _parseClasses(json['classes']),
    );
  }

  // Lista de nombres de clase sin vacíos ni espacios sobrantes.
  static List<String> _parseClasses(Object? value) {
    if (value is! List) return const [];
    return value
        .map((e) => e.toString().trim())
        .where((name) => name.isNotEmpty)
        .toList();
  }

  /// Texto del rol para mostrarlo en la tarjeta ("Alumno", "Profesor"...).
  String get roleLabel => role.label;

  /// Palabras por las que el listado puede filtrar a este usuario:
  /// su rol, "Tutor" si lo es, y sus clases.
  Set<String> get filterKeys => {
    role.label,
    if (role.isTutor) 'Tutor',
    ...classes,
  };
}
