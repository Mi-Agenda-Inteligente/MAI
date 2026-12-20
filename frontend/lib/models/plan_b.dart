/// Plan B de un tutor: una alternativa (nombre, descripción y pictogramas) que
/// más adelante se podrá asociar a las actividades. Coincide con PlanBResponse
/// de la API (GET /act/planb).
class PlanB {
  /// Identificador interno del plan B.
  final int id;
  /// Nombre visible del plan B.
  final String nombre;
  /// Descripción del plan B.
  final String descripcion;

  /// Ids de pictogramas de ARASAAC, en orden.
  final List<int> pictogramas;

  /// Crea un plan B con sus datos.
  const PlanB({
    required this.id,
    required this.nombre,
    this.descripcion = '',
    this.pictogramas = const [],
  });

  /// Crea un plan B a partir del JSON de la API.
  factory PlanB.fromJson(Map<String, dynamic> json) {
    final rawPictos = json['pictogramas'];
    return PlanB(
      id: (json['id'] as num).toInt(),
      nombre: ((json['nombre'] as String?) ?? '').trim(),
      descripcion: ((json['descripcion'] as String?) ?? '').trim(),
      pictogramas: rawPictos is List
          ? rawPictos.whereType<num>().map((n) => n.toInt()).toList()
          : const [],
    );
  }
}
