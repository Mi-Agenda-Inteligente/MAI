import 'package:flutter_test/flutter_test.dart';
import 'package:mai/models/activity.dart';

void main() {
  group('Activity.fromJson', () {
    test('separa título y descripción por el primer salto de línea', () {
      final activity = Activity.fromJson({
        'id': 1,
        'descripcion': '  Título  \n  Descripción larga  \nsegunda línea ',
        'fecha_inicio': '2026-11-04T08:30:00',
        'fecha_fin': '2026-11-04T10:45:00',
        'pictogramas': [1, 2, 0, 3, 4],
        'completa': true,
        'id_clase': 12,
        'planb_id': 7,
      });

      expect(activity.id, 1);
      expect(activity.title, 'Título');
      expect(activity.description, 'Descripción larga  \nsegunda línea');
      expect(activity.titlePictos, [1, 2]);
      expect(activity.descriptionPictos, [3, 4]);
      expect(activity.startDate, DateTime(2026, 11, 4));
      expect(activity.endDate, DateTime(2026, 11, 4));
      expect(activity.start, '08:30');
      expect(activity.end, '10:45');
      expect(activity.done, isTrue);
      expect(activity.classId, 12);
      expect(activity.planId, 7);
      expect(activity.isClassTask, isTrue);
      expect(activity.isCenterTask, isFalse);
    });

    test('interpreta una actividad sin descripción', () {
      final activity = Activity.fromJson({
        'id': 2,
        'fecha_inicio': '2026-11-04T08:00:00',
        'fecha_fin': '2026-11-04T09:00:00',
      });

      expect(activity.title, '');
      expect(activity.description, '');
      expect(activity.titlePictos, isEmpty);
      expect(activity.descriptionPictos, isEmpty);
      expect(activity.done, isFalse);
      expect(activity.classId, isNull);
      expect(activity.planId, isNull);
      expect(activity.isCenterTask, isFalse);
      expect(activity.isClassTask, isFalse);
    });

    test('reconoce tareas del centro con prefijo [CENTRO]', () {
      final activity = Activity.fromJson({
        'id': 3,
        'descripcion': '[CENTRO]\nPreparar mochila\nCon los libros',
        'fecha_inicio': '2026-11-04T08:00:00',
        'fecha_fin': '2026-11-05T09:00:00',
        'pictogramas': [5, 6],
      });

      expect(activity.isCenterTask, isTrue);
      expect(activity.title, 'Preparar mochila');
      expect(activity.description, 'Con los libros');
      expect(activity.titlePictos, [5, 6]);
      expect(activity.descriptionPictos, isEmpty);
    });

    test('reconoce una tarea del centro sin título ni descripción', () {
      final activity = Activity.fromJson({
        'id': 3,
        'descripcion': '[CENTRO]',
        'fecha_inicio': '2026-11-04T08:00:00',
        'fecha_fin': '2026-11-04T09:00:00',
      });

      expect(activity.isCenterTask, isTrue);
      expect(activity.title, '');
      expect(activity.description, '');
    });

    test('isDiningRoomTask exige tarea del centro y título comedor', () {
      final comedor = Activity.fromJson({
        'id': 1,
        'descripcion': '[CENTRO]\n  CoMeDoR  \n',
        'fecha_inicio': '2026-11-04T08:00:00',
        'fecha_fin': '2026-11-04T09:00:00',
      });
      final normal = Activity.fromJson({
        'id': 2,
        'descripcion': 'Comedor',
        'fecha_inicio': '2026-11-04T08:00:00',
        'fecha_fin': '2026-11-04T09:00:00',
      });

      expect(comedor.isDiningRoomTask, isTrue);
      expect(normal.isDiningRoomTask, isFalse);
    });

    test('ignora pictogramas no numéricos y sin separador', () {
      final sinSeparador = Activity.fromJson({
        'id': 1,
        'descripcion': 'Tarea',
        'fecha_inicio': '2026-11-04T08:00:00',
        'fecha_fin': '2026-11-04T09:00:00',
        'pictogramas': [1, 'x', 2.9, null],
      });
      expect(sinSeparador.titlePictos, [1, 2]);
      expect(sinSeparador.descriptionPictos, isEmpty);

      final noLista = Activity.fromJson({
        'id': 1,
        'descripcion': 'Tarea',
        'fecha_inicio': '2026-11-04T08:00:00',
        'fecha_fin': '2026-11-04T09:00:00',
        'pictogramas': '1,2',
      });
      expect(noLista.titlePictos, isEmpty);
    });

    test('interpreta fechas en formato DD/MM/AA o DD/MM/AAAA', () {
      final corta = Activity.fromJson({
        'id': 1,
        'fecha_inicio': '04/11/26',
        'fecha_fin': '05/12/2026',
      });
      expect(corta.startDate, DateTime(2026, 11, 4));
      expect(corta.endDate, DateTime(2026, 12, 5));
      expect(corta.start, '00:00');
      expect(corta.end, '00:00');
    });

    test('las fechas con hora inválida caen en epoch de forma controlada', () {
      final activity = Activity.fromJson({
        'id': 1,
        'fecha_inicio': 'no es una fecha',
        'fecha_fin': '2026-11-04T08:00:00',
      });
      expect(activity.startDate, DateTime(1970, 1, 1));
    });
  });

  group('Propiedades de Activity', () {
    Activity build({
      int id = 1,
      String title = 'Tarea',
      String description = '',
      DateTime? startDate,
      DateTime? endDate,
      String start = '08:00',
      String end = '09:00',
      bool done = false,
      int? classId,
      int? planId,
      bool isCenterTask = false,
    }) {
      return Activity(
        id: id,
        title: title,
        description: description,
        startDate: startDate ?? DateTime(2026, 11, 4),
        endDate: endDate ?? DateTime(2026, 11, 4),
        start: start,
        end: end,
        done: done,
        classId: classId,
        planId: planId,
        isCenterTask: isCenterTask,
      );
    }

    test('displayTitle prioriza título, luego descripción y luego Actividad', () {
      expect(build(title: 'Título', description: 'Desc').displayTitle, 'Título');
      expect(build(title: '', description: 'Desc').displayTitle, 'Desc');
      expect(build(title: '', description: '').displayTitle, 'Actividad');
    });

    test('isSingleDay, dateLabel y timeRange', () {
      final mismoDia = build();
      expect(mismoDia.isSingleDay, isTrue);
      expect(mismoDia.dateLabel, '04/11/26');
      expect(mismoDia.timeRange, '08:00 - 09:00');

      final variosDias = build(
        startDate: DateTime(2026, 11, 4),
        endDate: DateTime(2026, 11, 6),
        start: '08:15:00',
        end: '17:45:00',
      );
      expect(variosDias.isSingleDay, isFalse);
      expect(variosDias.dateLabel, '04/11/26 - 06/11/26');
      expect(variosDias.timeRange, '08:15 - 17:45');
    });

    test('occursOn compara solo el día e incluye ambos extremos', () {
      final activity = build(
        startDate: DateTime(2026, 11, 4),
        endDate: DateTime(2026, 11, 6),
      );
      expect(activity.occursOn(DateTime(2026, 11, 3, 23, 59)), isFalse);
      expect(activity.occursOn(DateTime(2026, 11, 4, 0, 1)), isTrue);
      expect(activity.occursOn(DateTime(2026, 11, 5, 15)), isTrue);
      expect(activity.occursOn(DateTime(2026, 11, 6, 23)), isTrue);
      expect(activity.occursOn(DateTime(2026, 11, 7)), isFalse);
    });

    test('compareTo ordena por fecha, hora de inicio e id', () {
      final a = build(id: 2, startDate: DateTime(2026, 11, 4), start: '09:00');
      final b = build(id: 1, startDate: DateTime(2026, 11, 4), start: '09:00');
      final c = build(id: 3, startDate: DateTime(2026, 11, 4), start: '08:30');
      final d = build(id: 0, startDate: DateTime(2026, 11, 3), start: '23:00');
      final e = build(id: 4, startDate: DateTime(2026, 11, 4), start: 'bad');

      expect([a, b, c, d, e]..sort(), [d, e, c, b, a]);
    });

    test('copyWith cambia solo los campos indicados', () {
      final original = build(
        done: false,
        classId: 3,
        planId: 8,
        isCenterTask: false,
      );
      final changed = original.copyWith(done: true, classId: 5, isCenterTask: true);

      expect(changed.done, isTrue);
      expect(changed.classId, 5);
      expect(changed.isCenterTask, isTrue);
      expect(changed.planId, 8);
      expect(original.done, isFalse);
    });
  });

  group('Codificación de actividades', () {
    test('encodeText recorta, normaliza saltos de título y omite descripción vacía', () {
      expect(Activity.encodeText('  Mi\n  tarea  ', '  '), 'Mi tarea');
      expect(Activity.encodeText('Título', '  Descripción  '), 'Título\nDescripción');
      expect(
        Activity.encodeText('Título\ncon salto', 'Desc', isCenterTask: true),
        '[CENTRO]\nTítulo con salto\nDesc',
      );
    });

    test('encodeText del centro sin descripción', () {
      expect(
        Activity.encodeText('Tarea centro', '', isCenterTask: true),
        '[CENTRO]\nTarea centro',
      );
    });

    test('encodePictos solo añade separador si hay pictos de descripción', () {
      expect(Activity.encodePictos([1, 2], []), [1, 2]);
      expect(Activity.encodePictos([1, 2], [3, 4]), [1, 2, 0, 3, 4]);
      expect(Activity.encodePictos([], [3]), [0, 3]);
    });

    test('encodeText y fromJson son compatibles (ida y vuelta)', () {
      final texto = Activity.encodeText(
        'Título',
        'Descripción',
        isCenterTask: true,
      );
      final pictos = Activity.encodePictos([1, 2], [3]);
      final activity = Activity.fromJson({
        'id': 1,
        'descripcion': texto,
        'pictogramas': pictos,
        'fecha_inicio': '2026-11-04T08:00:00',
        'fecha_fin': '2026-11-04T09:00:00',
      });

      expect(activity.isCenterTask, isTrue);
      expect(activity.title, 'Título');
      expect(activity.description, 'Descripción');
      expect(activity.titlePictos, [1, 2]);
      expect(activity.descriptionPictos, [3]);
    });
  });
}
