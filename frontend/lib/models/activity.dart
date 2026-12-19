import 'package:flutter/foundation.dart';
import '../api/api_client.dart';

class Activity implements Comparable<Activity> {
  static const pictoSeparator = 0;
  static const centerTaskPrefix = '[CENTRO]';

  final int id;
  final String title;
  final List<int> titlePictos;
  final String description;
  final List<int> descriptionPictos;
  final DateTime startDate;
  final DateTime endDate;
  final String start;
  final String end;
  final bool done;
  final int? classId;
  final bool isCenterTask;

  // Plan B asignado por un tutor (null = sin plan B).
  final int? planId;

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

  bool get isClassTask => classId != null;

  bool get isDiningRoomTask =>
      isCenterTask && title.toLowerCase().trim() == 'comedor';

  String get displayTitle {
    if (title.isNotEmpty) return title;
    if (description.isNotEmpty) return description;
    return 'Actividad';
  }

  bool get isSingleDay => startDate == endDate;

  String get dateLabel => isSingleDay
      ? ApiClient.formatDate(startDate)
      : '${ApiClient.formatDate(startDate)} - ${ApiClient.formatDate(endDate)}';

  bool occursOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(startDate) && !d.isAfter(endDate);
  }

  String get timeRange => '${_short(start)} - ${_short(end)}';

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
    final descriptionPictos =
    sep == -1 ? const <int>[] : ids.sublist(sep + 1);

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