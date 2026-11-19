import 'package:flutter/foundation.dart';
import '../api/api_client.dart';

// Una actividad de la agenda de un alumno, tal y como la devuelve la API
// (GET /alum/{id}/act).
//  - `title` y los pictogramas (`titlePictos`, `descriptionPictos`) son
//    ids de ARASAAC; el título puede venir vacío si hay pictogramas;
//  - `done` solo existe en la app (TODO: guardarlo cuando haya endpoint).
class Activity implements Comparable<Activity> {
  final int id;
  final String? title; // Texto del título (puede ser vacío si hay pictos).
  final List<int> titlePictos; // Ids de ARASAAC del título.
  final DateTime date; // Día de la actividad (la API lo llama "fecha").
  final String start; // Hora de inicio, "08:30" (API: "hora_inicio").
  final String end; // Hora de fin, "09:00" (API: "hora_final").
  final String? description; // Opcional (API: "descripcion").
  final List<int> descriptionPictos; // Ids de ARASAAC de la descripción.
  final bool done; // Solo local, la API aún no lo guarda.

  const Activity({
    required this.id,
    this.title,
    this.titlePictos = const [],
    required this.date,
    required this.start,
    required this.end,
    this.description,
    this.descriptionPictos = const [],
    this.done = false,
  });

  // region Datos para mostrar

  // Texto principal para mostrar (lo que antes era `title`): el título;
  // si no hay, la descripción; si tampoco, un texto genérico.
  String get displayTitle {
    final t = title;
    if (t != null && t.isNotEmpty) return t;
    final text = description;
    return (text == null || text.isEmpty) ? 'Actividad' : text;
  }

  // Fecha para mostrar, con el mismo formato que usa la API ("04/11/26").
  String get dateLabel => ApiClient.formatDate(date);

  // Horas para mostrar: "08:30 - 09:00".
  String get timeRange => '${_short(start)} - ${_short(end)}';

  // endregion

  // region Conversión desde la API

  // Crea una Activity a partir del JSON que manda la API.
  factory Activity.fromJson(Map<String, dynamic> json) {
    return Activity(
      id: json['id'] as int,
      title: json['title'] as String?,
      titlePictos: _parseIds(json['titlePictos']),
      date: _parseDate(json['fecha'] as String),
      start: json['hora_inicio'] as String,
      end: json['hora_final'] as String,
      description: json['descripcion'] as String?,
      descriptionPictos: _parseIds(json['descriptionPictos']),
    );
  }

  // Lista de ids de pictogramas. Si viene nula, lista vacía.
  static List<int> _parseIds(dynamic value) {
    if (value is! List) return const [];
    return value.whereType<num>().map((n) => n.toInt()).toList();
  }

  // Convierte "04/11/26" (o "04/11/2026") en una fecha. Si la API mandara
  // otro formato (por ejemplo "2026-11-04") también se entiende. Si no se
  // reconoce, se avisa por consola y la actividad se va al principio.
  static DateTime _parseDate(String value) {
    final parts = value.split('/');
    if (parts.length == 3) {
      final day = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      var year = int.tryParse(parts[2]);
      if (day != null && month != null && year != null) {
        // Año de dos cifras: "26" -> 2026.
        if (year < 100) year += 2000;
        return DateTime(year, month, day);
      }
    }
    final iso = DateTime.tryParse(value);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);

    debugPrint('Fecha de actividad no reconocida: $value');
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  // endregion

  // region Orden

  // Ordena por fecha y, dentro del mismo día, por hora de inicio.
  // Se compara como fecha y minutos, no como texto: con "DD/MM/AA" el
  // orden alfabético saldría mal.
  @override
  int compareTo(Activity other) {
    final byDate = date.compareTo(other.date);
    if (byDate != 0) return byDate;
    final byStart = _minutes(start).compareTo(_minutes(other.start));
    if (byStart != 0) return byStart;
    return id.compareTo(other.id);
  }

  // "08:30" -> 510 minutos. Si no se entiende, cuenta como 0.
  static int _minutes(String time) {
    final parts = time.split(':');
    if (parts.length < 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  // Si la hora viniera con segundos ("08:30:00"), se muestra solo "08:30".
  static String _short(String time) {
    return time.length > 5 ? time.substring(0, 5) : time;
  }

  // endregion

  Activity copyWith({bool? done}) {
    return Activity(
      id: id,
      title: title,
      titlePictos: titlePictos,
      date: date,
      start: start,
      end: end,
      description: description,
      descriptionPictos: descriptionPictos,
      done: done ?? this.done,
    );
  }
}