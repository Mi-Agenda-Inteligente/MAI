// Roles que existen en la API. Cada uno guarda dos textos:
//  - apiName: cómo lo escribe la API ("Alumno")
//  - label: cómo se muestra en pantalla ("Alumno", "Administradora"...)
enum UserRole {
  admin('Admin', 'Administradora'),
  student('Alumno', 'Alumno'),
  teacher('Profesor', 'Profesor'),
  family('Familiar', 'Familiar');

  // Texto que usa la API.
  final String apiName;

  // Texto que se muestra en pantalla.
  final String label;

  const UserRole(this.apiName, this.label);

  // Convierte el texto de la API en un rol de la app.
  // Si llega un valor desconocido, usa "alumno" para no romper nada.
  static UserRole fromApi(String value) {
    return UserRole.values.firstWhere(
          (r) => r.apiName == value,
      orElse: () => UserRole.student,
    );
  }

  // Un tutor es un profesor o un familiar.
  bool get isTutor => this == teacher || this == family;
}

// Un usuario tal y como lo devuelve GET /users.
class AppUser {
  final String id; // UUID que genera la API
  final String username; // Nombre de usuario (la API no tiene "nombre")
  final UserRole role; // Admin, Alumno, Profesor o Familiar
  final String? className; // Clase (en la API se llama "class"); null = sin clase

  const AppUser({
    required this.id,
    required this.username,
    required this.role,
    this.className,
  });

  // Crea un AppUser a partir del JSON que manda la API.
  // "class" es palabra reservada en Dart, por eso el campo se llama className.
  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      username: json['username'] as String,
      role: UserRole.fromApi(json['role'] as String),
      className: _blankToNull(json['class'] as String?),
    );
  }

  // Una clase vacía ("" o solo espacios) cuenta como "sin clase". Así es como
  // se quita a un alumno de su clase: se le manda una clase vacía a la API.
  static String? _blankToNull(String? value) =>
      (value == null || value.trim().isEmpty) ? null : value.trim();

  // Texto del rol para mostrarlo en la tarjeta ("Alumno", "Profesor"...).
  String get roleLabel => role.label;

  // Palabras por las que el listado puede filtrar a este usuario:
  // su rol, "Tutor" si lo es, y su clase si tiene.
  Set<String> get filterKeys => {
    role.label,
    if (role.isTutor) 'Tutor',
    if (className != null && className!.isNotEmpty) className!,
  };
}