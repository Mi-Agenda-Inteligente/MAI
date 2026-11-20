import 'package:flutter/foundation.dart';
import '../api/api_client.dart';

// Una actividad de la agenda de un alumno, tal y como la devuelve la API
// (GET /alum/{id}/act).
//
// La API solo tiene UNA descripción y UNA lista de pictogramas, pero la app
// muestra título y descripción por separado. Para eso se guardan juntos:
//  - texto: "título\ndescripción" (la primera línea es el título);
//  - pictogramas: [pictos del título, 0, pictos de la descripción].
// `fromJson` los separa al leer y `encodeText` / `encodePictos` los juntan
// al guardar. Si el equipo cambia la API, solo hay que tocar aquí.
class Activity implements Comparable<Activity> {
  /// Id que separa los pictogramas del título de los de la descripción.
  /// La API admite enteros desde 0 y no es un pictograma real de ARASAAC.
  static const pictoSeparator = 0;

  final int id;
  final String title; // Primera línea del texto guardado.
  final List<int> titlePictos; // Ids de ARASAAC del título.
  final String description; // Resto del texto guardado (puede ser vacío).
  final List<int> descriptionPictos; // Ids de ARASAAC de la descripción.
  final DateTime date; // Día de la actividad (la API lo llama "fecha").
  final String start; // Hora de inicio, "08:30" (API: "hora_inicio").
  final String end; // Hora de fin, "09:00" (API: "hora_final").
  final bool done; // API: "completa".

  const Activity({
    required this.id,
    this.title = '',
    this.titlePictos = const [],
    this.description = '',
    this.descriptionPictos = const [],
    required this.date,
    required this.start,
    required this.end,
    this.done = false,
  });

  // region Datos para mostrar

  // Texto principal para mostrar: el título; si no hay, la descripción; si
  // tampoco, un texto genérico (por ejemplo, si solo hay pictogramas).
  String get displayTitle {
    if (title.isNotEmpty) return title;
    if (description.isNotEmpty) return description;
    return 'Actividad';
  }

  // Fecha para mostrar, con el mismo formato que usa la API ("04/11/26").
  String get dateLabel => ApiClient.formatDate(date);

  // Horas para mostrar: "08:30 - 09:00".
  String get timeRange => '${_short(start)} - ${_short(end)}';

  // endregion

  // region Conversión desde la API

  // Crea una Activity a partir del JSON que manda la API.
  factory Activity.fromJson(Map<String, dynamic> json) {
    // Texto: la primera línea es el título y el resto, la descripción.
    final text = (json['descripcion'] as String?) ?? '';
    final newline = text.indexOf('\n');
    final title = newline == -1 ? text : text.substring(0, newline);
    final description = newline == -1 ? '' : text.substring(newline + 1);

    // Pictogramas: lo que va antes del separador es del título y lo que va
    // después, de la descripción. Sin separador, todos son del título.
    final ids = _parseIds(json['pictogramas']);
    final sep = ids.indexOf(pictoSeparator);
    final titlePictos = sep == -1 ? ids : ids.sublist(0, sep);
    final descriptionPictos =
    sep == -1 ? const <int>[] : ids.sublist(sep + 1);

    return Activity(
      id: json['id'] as int,
      title: title.trim(),
      titlePictos: titlePictos,
      description: description.trim(),
      descriptionPictos: descriptionPictos,
      date: _parseDate(json['fecha'] as String),
      start: json['hora_inicio'] as String,
      end: json['hora_final'] as String,
      done: json['completa'] == true,
    );
  }

  // Une título y descripción en el único texto que guarda la API.
  // El título va en una sola línea: si trajera saltos, se cambian por espacios.
  static String encodeText(String title, String description) {
    final t = title.trim().replaceAll(RegExp(r'\s*\n\s*'), ' ');
    final d = description.trim();
    return d.isEmpty ? t : '$t\n$d';
  }

  // Une los pictogramas del título y de la descripción en la lista única.
  static List<int> encodePictos(List<int> title, List<int> description) {
    if (description.isEmpty) return title;
    return [...title, pictoSeparator, ...description];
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
      description: description,
      descriptionPictos: descriptionPictos,
      date: date,
      start: start,
      end: end,
      done: done ?? this.done,
    );
  }
}