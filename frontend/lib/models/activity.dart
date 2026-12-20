import 'package:flutter/foundation.dart';

import '../api/api_client.dart';

/// Actividad de un alumno o de una clase, con sus pictogramas y fechas.
class Activity implements Comparable<Activity> {
  /// Id separador entre los pictogramas del título y los de la descripción.
  static const pictoSeparator = 0;
  /// Prefijo que marca una descripción como tarea de centro.
  static const centerTaskPrefix = '[CENTRO]';

  /// Identificador interno de la actividad.
  final int id;
  /// Título visible de la actividad.
  final String title;
  /// Pictogramas que acompañan al título, en orden.
  final List<int> titlePictos;
  /// Descripción opcional de la actividad.
  final String description;
  /// Pictogramas que acompañan a la descripción, en orden.
  final List<int> descriptionPictos;
  /// Día de inicio de la actividad (sin hora).
  final DateTime startDate;
  /// Día de fin de la actividad (sin hora).
  final DateTime endDate;
  /// Hora de inicio en formato `HH:MM`.
  final String start;
  /// Hora de fin en formato `HH:MM`.
  final String end;
  /// Indica si la actividad está completada.
  final bool done;
  /// Identificador de la clase si la actividad pertenece a una clase.
  final int? classId;
  /// Indica si la actividad es una tarea de centro.
  final bool isCenterTask;

  /// Plan B asignado por un tutor (null = sin plan B).
  final int? planId;

  /// Crea una actividad con todos sus datos.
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
    this.planId,
  });

  /// Indica si la actividad pertenece a una clase.
  bool get isClassTask => classId != null;

  /// Indica si es la tarea de centro correspondiente al comedor.
  bool get isDiningRoomTask =>
      isCenterTask && title.toLowerCase().trim() == 'comedor';

  /// Título alternativo: usa la descripción o "Actividad" si falta el título.
  String get displayTitle {
    if (title.isNotEmpty) return title;
    if (description.isNotEmpty) return description;
    return 'Actividad';
  }

  /// Indica si la actividad empieza y termina el mismo día.
  bool get isSingleDay => startDate == endDate;

  /// Fecha legible de la actividad, con rango si dura varios días.
  String get dateLabel => isSingleDay
      ? ApiClient.formatDate(startDate)
      : '${ApiClient.formatDate(startDate)} - ${ApiClient.formatDate(endDate)}';

  /// Comprueba si la actividad ocurre en el día indicado.
  bool occursOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(startDate) && !d.isAfter(endDate);
  }

  /// Rango horario de la actividad para mostrar en pantalla.
  String get timeRange => '${_short(start)} - ${_short(end)}';

  /// Crea una actividad a partir del JSON que devuelve la API.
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

    final newline = rawText.indexOf('\n');
    final title = newline == -1 ? rawText : rawText.substring(0, newline);
    final description = newline == -1 ? '' : rawText.substring(newline + 1);

    final ids = _parseIds(json['pictogramas']);
    final sep = ids.indexOf(pictoSeparator);
    final titlePictos = sep == -1 ? ids : ids.sublist(0, sep);
    final descriptionPictos = sep == -1 ? const <int>[] : ids.sublist(sep + 1);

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
      planId: (json['planb_id'] as num?)?.toInt(),
    );
  }

  /// Codifica título y descripción en el texto único que guarda la API.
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

  /// Une los pictogramas de título y descripción separados por `pictoSeparator`.
  static List<int> encodePictos(List<int> title, List<int> description) {
    if (description.isEmpty) return title;
    return [...title, pictoSeparator, ...description];
  }

  static List<int> _parseIds(dynamic value) {
    if (value is! List) return const [];
    return value.whereType<num>().map((n) => n.toInt()).toList();
  }

  static DateTime _parseDate(String value) {
    final parts = value.split('/');
    if (parts.length == 3) {
      final day = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      var year = int.tryParse(parts[2]);
      if (day != null && month != null && year != null) {
        if (year < 100) year += 2000;
        return DateTime(year, month, day);
      }
    }
    final iso = DateTime.tryParse(value);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);

    debugPrint('Fecha de actividad no reconocida: $value');
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  static DateTime _parseDateTime(String value) {
    return DateTime.tryParse(value) ?? _parseDate(value);
  }

  static String _hhmm(DateTime t) {
    return '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  int compareTo(Activity other) {
    final byDate = startDate.compareTo(other.startDate);
    if (byDate != 0) return byDate;
    final byStart = _minutes(start).compareTo(_minutes(other.start));
    if (byStart != 0) return byStart;
    return id.compareTo(other.id);
  }

  static int _minutes(String time) {
    final parts = time.split(':');
    if (parts.length < 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  static String _short(String time) {
    return time.length > 5 ? time.substring(0, 5) : time;
  }

  /// Devuelve una copia de la actividad cambiando solo los campos indicados.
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
      planId: planId,
    );
  }
}
