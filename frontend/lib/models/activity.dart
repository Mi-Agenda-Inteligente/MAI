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

  /// Prefijo guardado al inicio de `descripcion` para marcar tareas del centro.
  static const centerTaskPrefix = '[CENTRO]';

  final int id;
  final String title; // Primera línea del texto guardado.
  final List<int> titlePictos; // Ids de ARASAAC del título.
  final String description; // Resto del texto guardado (puede ser vacío).
  final List<int> descriptionPictos; // Ids de ARASAAC de la descripción.
  // La API manda fecha y hora juntas ("fecha_inicio" y "fecha_fin"); aquí se
  // separan en día y hora para usarlos más cómodamente.
  final DateTime startDate; // Día de inicio (sin hora).
  final DateTime endDate; // Día de fin (sin hora).
  final String start; // Hora de inicio, "08:30".
  final String end; // Hora de fin, "09:00".
  final bool done; // API: "completa".
  final int? classId; // Id de la clase si proviene de GET /class/{id}/act.
  final bool isCenterTask; // true si es una tarea del centro asignada por admin.

  const Activity({
    required this.id,
    this.title = '',
    this.titlePictos = const [],
    this.description = '',
    this.descriptionPictos = const [],
    required this.startDate,
    required this.endDate,
    required this.start,
    required this.end,
    this.done = false,
    this.classId,
    this.isCenterTask = false,
  });

  // true si la actividad pertenece a una clase.
  bool get isClassTask => classId != null;

  // region Datos para mostrar

  // Texto principal para mostrar: el título; si no hay, la descripción; si
  // tampoco, un texto genérico (por ejemplo, si solo hay pictogramas).
  String get displayTitle {
    if (title.isNotEmpty) return title;
    if (description.isNotEmpty) return description;
    return 'Actividad';
  }

  // true si la actividad empieza y acaba el mismo día.
  bool get isSingleDay => startDate == endDate;

  // Fecha para mostrar, con el mismo formato que usa la API ("04/11/26").
  // Si abarca varios días, se muestra el rango: "04/11/26 - 06/11/26".
  String get dateLabel => isSingleDay
      ? ApiClient.formatDate(startDate)
      : '${ApiClient.formatDate(startDate)} - ${ApiClient.formatDate(endDate)}';

  // true si la actividad está activa en el día indicado (entre el día de
  // inicio y el de fin, ambos incluidos).
  bool occursOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(startDate) && !d.isAfter(endDate);
  }

  // Horas para mostrar: "08:30 - 09:00".
  String get timeRange => '${_short(start)} - ${_short(end)}';

  // endregion

  // region Conversión desde la API

  // Crea una Activity a partir del JSON que manda la API.
  factory Activity.fromJson(Map<String, dynamic> json) {
    var rawText = (json['descripcion'] as String?) ?? '';
    var isCenter = false;
    if (rawText.startsWith('$centerTaskPrefix\n')) {
      isCenter = true;
      rawText = rawText.substring(centerTaskPrefix.length + 1);
    } else if (rawText == centerTaskPrefix) {
      isCenter = true;
      rawText = '';
    }

    // Texto: la primera línea es el título y el resto, la descripción.
    final newline = rawText.indexOf('\n');
    final title = newline == -1 ? rawText : rawText.substring(0, newline);
    final description = newline == -1 ? '' : rawText.substring(newline + 1);

    // Pictogramas: lo que va antes del separador es del título y lo que va
    // después, de la descripción. Sin separador, todos son del título.
    final ids = _parseIds(json['pictogramas']);
    final sep = ids.indexOf(pictoSeparator);
    final titlePictos = sep == -1 ? ids : ids.sublist(0, sep);
    final descriptionPictos =
    sep == -1 ? const <int>[] : ids.sublist(sep + 1);

    // La API manda fecha y hora juntas: "2026-11-03T10:00:00".
    final startAt = _parseDateTime(json['fecha_inicio'] as String);
    final endAt = _parseDateTime(json['fecha_fin'] as String);

    return Activity(
      id: json['id'] as int,
      title: title.trim(),
      titlePictos: titlePictos,
      description: description.trim(),
      descriptionPictos: descriptionPictos,
      startDate: DateTime(startAt.year, startAt.month, startAt.day),
      endDate: DateTime(endAt.year, endAt.month, endAt.day),
      start: _hhmm(startAt),
      end: _hhmm(endAt),
      done: json['completa'] == true,
      classId: (json['id_clase'] as num?)?.toInt(),
      isCenterTask: isCenter,
    );
  }

  // Une título y descripción en el único texto que guarda la API.
  // El título va en una sola línea: si trajera saltos, se cambian por espacios.
  static String encodeText(
      String title,
      String description, {
        bool isCenterTask = false,
      }) {
    final t = title.trim().replaceAll(RegExp(r'\s*\n\s*'), ' ');
    final d = description.trim();
    final body = d.isEmpty ? t : '$t\n$d';
    return isCenterTask ? '$centerTaskPrefix\n$body' : body;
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

  // Convierte "2026-11-03T10:00:00" en fecha y hora. Si no se reconoce, se
  // prueba con el formato antiguo ("04/11/26").
  static DateTime _parseDateTime(String value) {
    return DateTime.tryParse(value) ?? _parseDate(value);
  }

  // Hora de una fecha como "08:30".
  static String _hhmm(DateTime t) {
    return '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';
  }

  // endregion

  // region Orden

  // Ordena por día de inicio y, dentro del mismo día, por hora de inicio.
  // Se compara como fecha y minutos, no como texto: con "DD/MM/AA" el
  // orden alfabético saldría mal.
  @override
  int compareTo(Activity other) {
    final byDate = startDate.compareTo(other.startDate);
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

  Activity copyWith({bool? done, int? classId, bool? isCenterTask}) {
    return Activity(
      id: id,
      title: title,
      titlePictos: titlePictos,
      description: description,
      descriptionPictos: descriptionPictos,
      startDate: startDate,
      endDate: endDate,
      start: start,
      end: end,
      done: done ?? this.done,
      classId: classId ?? this.classId,
      isCenterTask: isCenterTask ?? this.isCenterTask,
    );
  }
}