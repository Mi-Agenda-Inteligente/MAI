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

class UiPictos {
  UiPictos._();

  // Barra inferior del alumno.
  static const home = TaskPicto('Inicio', search: 'casa');
  static const today = TaskPicto('Hoy', search: 'hoy');
  static const week = TaskPicto('Semana', search: 'calendario');
  static const completed = TaskPicto('Completadas', search: 'terminar');

  // Navegación.
  static const back = TaskPicto('Volver', search: 'volver');
  static const exit = TaskPicto('Salir', search: 'salir');

  // Acciones sobre actividades.
  static const add = TaskPicto('Añadir', search: 'botón más');
  static const finish = TaskPicto('Terminar', search: 'terminar');
  static const done = TaskPicto('Hecha', search: 'hecho');
  static const edit = TaskPicto('Editar', search: 'escribir');
  static const discard = TaskPicto('Descartar', search: 'cerrar');
  static const retry = TaskPicto('Reintentar', search: 'repetir');

  // Formularios: guardar, cancelar y dar por terminada una elección. Son
  // distintos de "Hecha" y "Descartar" a propósito: esos dos significan otra
  // cosa en la agenda y cada concepto debe llevar siempre el mismo dibujo.
  static const save = TaskPicto('Guardar', search: 'guardar');
  static const cancel = TaskPicto('Cancelar', id: 27393);
  static const ready = TaskPicto('Listo', search: 'listo');

  // Contenido.
  static const activity = TaskPicto('Actividad', search: 'tarea');
  static const clock = TaskPicto('Hora', search: 'reloj');

  // Avisos.
  static const nothing = TaskPicto('Nada', search: 'nada');
  static const problem = TaskPicto('Problema', search: 'problema');

  // Todos, para la pantalla de revisión.
  static const all = <TaskPicto>[
    home,
    today,
    week,
    completed,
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
}

// endregion

// region Componente

// Un pictograma y su texto, según las opciones del alumno (Session):
//  - con pictogramas activados: se dibuja el pictograma (y el texto, que
//    siempre se muestra junto a él);
//  - sin pictogramas: solo el texto.
// El texto va siempre en `Semantics`, para los lectores de pantalla, y el
// pictograma no se lee (así no se dice dos veces).
// El personal (tutores y administración) siempre tiene pictogramas y texto.
// `showPictos` y `showText` permiten forzar uno u otro en un caso concreto.
class PictoLabel extends StatelessWidget {
  final TaskPicto picto;
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  // Lado del pictograma.
  final double pictoSize;

  // Separación entre el pictograma y el texto.
  final double gap;

  // horizontal: pictograma a la izquierda; vertical: pictograma arriba.
  final Axis direction;

  final bool? showPictos;
  final bool? showText;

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
  });

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final pictos = showPictos ?? session.showPictograms;
    final textOn = showText ?? session.showText;
    // Si no hay pictogramas, siempre sale el texto (nunca un botón vacío).
    final drawText = textOn || !pictos;

    final children = <Widget>[
      if (pictos) TaskPictoImage(picto, size: pictoSize),
      if (pictos && drawText)
        SizedBox(
          width: direction == Axis.horizontal ? gap : 0,
          height: direction == Axis.vertical ? gap : 0,
        ),
      if (drawText)
        Flexible(child: Text(text, style: style, textAlign: textAlign)),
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