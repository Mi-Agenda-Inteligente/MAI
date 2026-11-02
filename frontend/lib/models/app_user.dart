enum UserRole { student, tutor, admin }

enum TutorKind { family, teacher }

class AppUser {
  final int id;
  final String name;
  final UserRole role;
  final TutorKind? tutorKind; // solo si role == tutor
  final List<String> tags; // Motriz, Visual...

  const AppUser({
    required this.id,
    required this.name,
    required this.role,
    this.tutorKind,
    this.tags = const [],
  });

  String get roleLabel {
    switch (role) {
      case UserRole.student:
        return 'Alumno';
      case UserRole.admin:
        return 'Administradora';
      case UserRole.tutor:
        return tutorKind == TutorKind.family
            ? 'Tutor (familiar)'
            : 'Tutor (profesor)';
    }
  }

  /// Etiquetas por las que se puede filtrar: rol, tipo de tutor y etiquetas.
  Set<String> get filterKeys => {
    if (role == UserRole.student) 'Alumno',
    if (role == UserRole.tutor) 'Tutor',
    if (tutorKind == TutorKind.family) 'Familiar',
    if (tutorKind == TutorKind.teacher) 'Profesor',
    ...tags,
  };
}