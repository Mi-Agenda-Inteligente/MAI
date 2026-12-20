import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/session.dart';
import 'task_pictos.dart';

// Pictogramas de la propia interfaz (botones, barra inferior, avisos...) y el
// componente que los dibuja junto al texto.
//
// Cada concepto ("volver", "salir", "hoy"...) se define UNA sola vez aquí, y
// todas las pantallas lo reutilizan: así el mismo concepto lleva siempre el
// mismo dibujo, que es lo que lo hace fácil de aprender.
//
// Los dibujos se buscan en ARASAAC por la palabra `search` (ver task_pictos.dart).
// Esa búsqueda devuelve el primer resultado, que no siempre es el más claro.
// Para revisarlos hay una pantalla de depuración (ui_pictos_preview_screen.dart);
// cuando un dibujo no guste, se fija a mano: TaskPicto('Volver', id: 1234).

// region Catálogo

/// Catálogo único de pictogramas usados en la interfaz de MAI.
class UiPictos {
  UiPictos._();

  /// Barra inferior del alumno.
  static const home = TaskPicto('Inicio', search: 'casa');
  /// Pestaña Hoy de la barra inferior.
  static const today = TaskPicto('Hoy', search: 'hoy');
  /// Pestaña Semana de la barra inferior.
  static const week = TaskPicto('Semana', search: 'calendario');
  /// Pestaña Completadas de la barra inferior.
  static const completed = TaskPicto('Completadas', search: 'terminar');
  /// Pestaña Ajustes de la barra inferior.
  static const settings = TaskPicto(
    'Ajustes',
    search: 'botón de configuración',
  );

  /// Navegación.
  static const back = TaskPicto('Volver', search: 'volver');
  /// Botón Salir.
  static const exit = TaskPicto('Salir', search: 'salir');

  /// Acciones sobre actividades.
  static const add = TaskPicto('Añadir', search: 'botón más');
  /// Acción Terminar una actividad o selección.
  static const finish = TaskPicto('Terminar', search: 'terminar');
  /// Estado Hecha de una actividad.
  static const done = TaskPicto('Hecha', search: 'hecho');
  /// Acción Editar.
  static const edit = TaskPicto('Editar', search: 'escribir');
  /// Acción Descartar.
  static const discard = TaskPicto('Descartar', search: 'cerrar');
  /// Acción Reintentar.
  static const retry = TaskPicto('Reintentar', search: 'repetir');

  /// Formularios: guardar, cancelar y dar por terminada una elección. Son
  /// distintos de "Hecha" y "Descartar" a propósito: esos dos significan otra
  /// cosa en la agenda y cada concepto debe llevar siempre el mismo dibujo.
  static const save = TaskPicto('Guardar', search: 'guardar');
  /// Acción Cancelar de un formulario.
  static const cancel = TaskPicto('Cancelar', id: 27393);
  /// Acción Listo para confirmar una elección.
  static const ready = TaskPicto('Listo', search: 'listo');

  /// Contenido.
  static const activity = TaskPicto('Actividad', search: 'tarea');
  /// Campo Hora de una actividad.
  static const clock = TaskPicto('Hora', search: 'reloj');

  /// Avisos.
  static const nothing = TaskPicto('Nada', search: 'nada');
  /// Aviso de problema o error.
  static const problem = TaskPicto('Problema', search: 'problema');

  /// Todos, para la pantalla de revisión.
  static const all = <TaskPicto>[
    home,
    today,
    week,
    completed,
    settings,
    back,
    exit,
    add,
    finish,
    done,
    edit,
    discard,
    retry,
    save,
    cancel,
    ready,
    activity,
    clock,
    nothing,
    problem,
  ];

  // region Iconos de reserva

  // Icono de Material de cada concepto, para cuando el alumno NO tiene
  // activados los pictogramas: así el concepto sigue llevando un símbolo
  // (siempre el mismo) junto al texto. Los de la barra inferior son los mismos
  // que usa StudentShell, y el de salir, el del botón "Salir".
  // Es `final` y no `const` porque no sé si TaskPicto redefine `==`.
  static final Map<TaskPicto, IconData> _fallbackIcons = {
    home: Icons.home_outlined,
    today: Icons.today_outlined,
    week: Icons.calendar_view_week_outlined,
    completed: Icons.check_circle_outline,
    settings: Icons.settings_outlined,
    back: Icons.arrow_back,
    exit: Icons.logout_rounded,
    add: Icons.add,
    finish: Icons.task_alt,
    done: Icons.check,
    edit: Icons.edit_outlined,
    discard: Icons.close,
    retry: Icons.refresh,
    save: Icons.save_outlined,
    cancel: Icons.cancel_outlined,
    ready: Icons.done_all,
    activity: Icons.assignment_outlined,
    clock: Icons.schedule,
    nothing: Icons.inbox_outlined,
    problem: Icons.error_outline,
  };

  /// Icono de reserva de un pictograma (null si no tiene).
  static IconData? iconFor(TaskPicto picto) => _fallbackIcons[picto];

  // endregion
}

// endregion

// region Componente

/// Un pictograma y su texto, según las opciones del alumno (Session):
///  - con pictogramas activados: se dibuja el pictograma (y el texto, que
///    siempre se muestra junto a él);
///  - sin pictogramas: el texto, con un icono de Material al lado (ver
///    UiPictos.iconFor) para que el concepto no se quede sin símbolo.
/// El texto va siempre en `Semantics`, para los lectores de pantalla, y el
/// pictograma no se lee (así no se dice dos veces).
/// El personal (tutores y administración) siempre tiene pictogramas y texto.
/// `showPictos` y `showText` permiten forzar uno u otro en un caso concreto.
/// Si se fuerza `showPictos`, no se pone icono de reserva (se respeta lo pedido).
/// `fallbackIcon: false` lo quita también cuando se sigue la opción del alumno.
class PictoLabel extends StatelessWidget {
  /// Pictograma que se dibuja o sustituye por su icono de reserva.
  final TaskPicto picto;
  /// Texto que acompaña al pictograma.
  final String text;
  /// Estilo aplicado al texto y al icono de reserva.
  final TextStyle? style;
  /// Alineación horizontal del texto.
  final TextAlign? textAlign;

  /// Lado del pictograma.
  final double pictoSize;

  /// Separación entre el pictograma y el texto.
  final double gap;

  /// horizontal: pictograma a la izquierda; vertical: pictograma arriba.
  final Axis direction;

  /// Fuerza si se muestran pictogramas; null sigue la opción del alumno.
  final bool? showPictos;
  /// Fuerza si se muestra texto; null sigue la opción del alumno.
  final bool? showText;

  /// true = sin pictogramas se enseña un icono de Material en su lugar.
  final bool fallbackIcon;

  /// Crea una etiqueta con pictograma y texto configurables.
  const PictoLabel({
    super.key,
    required this.picto,
    required this.text,
    this.style,
    this.textAlign,
    this.pictoSize = 36,
    this.gap = 10,
    this.direction = Axis.horizontal,
    this.showPictos,
    this.showText,
    this.fallbackIcon = true,
  });

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final pictos = showPictos ?? session.showPictograms;
    final textOn = showText ?? session.showText;
    // Si no hay pictogramas, siempre sale el texto (nunca un botón vacío).
    final drawText = textOn || !pictos;

    // Sin pictogramas (y solo si se sigue la opción del alumno), se usa el
    // icono de reserva del concepto, si lo tiene.
    final IconData? icon = (!pictos && fallbackIcon && showPictos == null)
        ? UiPictos.iconFor(picto)
        : null;
    final hasSymbol = pictos || icon != null;

    final children = <Widget>[
      if (pictos) TaskPictoImage(picto, size: pictoSize),
      if (icon != null) Icon(icon, size: pictoSize * 0.8, color: style?.color),
      if (hasSymbol && drawText)
        SizedBox(
          width: direction == Axis.horizontal ? gap : 0,
          height: direction == Axis.vertical ? gap : 0,
        ),
      if (drawText)
        Flexible(
          child: Text(text, style: style, textAlign: textAlign),
        ),
    ];

    return Semantics(
      label: text,
      excludeSemantics: true,
      child: direction == Axis.horizontal
          ? Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: children,
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: children,
            ),
    );
  }
}

// endregion
