import 'package:flutter/material.dart';

// Opciones de un alumno (se eligen al crear su cuenta o al editarlo).
//
// Se dividen en dos grupos, cada uno con su pantalla:
//  - Accesibilidad: la configuran solo el personal (admin, profesor...).
//  - Personalización: la podrá cambiar también el propio alumno.
//
// En la API van en DOS objetos distintos (son dos tablas en la BD):
//  - `opciones_accesibilidad`: las de accesibilidad.
//  - `opciones_personalizacion`: las de personalización (confeti, etc.).
// Las pantallas construyen un único mapa con todas las claves y
// `splitOptionsForApi` (más abajo) lo reparte al enviarlo.
// En pantalla, las de accesibilidad se muestran como un desplegable con tres
// valores: Vacío y dos más. Según la opción, son Avanzado / Básico
// (independencia) o Sí / No (el resto); ver `AccessibilityKind`.
//
// Nota: el texto se muestra SIEMPRE al alumno (decisión del equipo), así que
// ya no hay opción `alumno_texto`. La API la sigue teniendo con valor por
// defecto `true`, y la app no la lee ni la envía.

// region Datos de entrada de personalización

/// Lo que necesita la pantalla de personalización. Lo prepara la pantalla de
/// accesibilidad y llega por la ruta (`extra`).
class PersonalizationArgs {
  /// Nombre del alumno, para el texto de la pantalla.
  final String username;

  /// Texto del botón de confirmar ("Crear alumno", "Guardar cambios").
  final String confirmLabel;

  /// Se ejecuta al confirmar, con las opciones de personalización elegidas
  /// aquí (confeti, tamaño de letra, tema y recordatorios). La pantalla de
  /// accesibilidad ya les suma las suyas antes de llamar a quien abrió el flujo.
  /// Si algo falla debe lanzar una ApiException: su mensaje se muestra en pantalla.
  final Future<void> Function(Map<String, dynamic> options) onConfirm;

  /// Valores con los que arranca la pantalla, por clave de opción (por ejemplo,
  /// {"confeti": false, "tema": "verde"}). Se usa al editar un alumno que ya
  /// los tiene guardados. Si es null, o falta una clave, se usa el valor por
  /// defecto (confeti desactivado, letra normal, tema azul, recordatorios activos).
  final Map<String, dynamic>? initialPersonalization;

  /// Si es true, bloquea la selección de confeti por tener menos estímulos.
  final bool? lessStimuli;

  /// Si es true, muestra solo los temas exclusivos de contraste alto.
  final bool? highContrast;

  /// Crea los argumentos para la pantalla de personalización.
  const PersonalizationArgs({
    required this.username,
    required this.confirmLabel,
    required this.onConfirm,
    this.initialPersonalization,
    this.lessStimuli,
    this.highContrast,
  });
}

// endregion

// region Valor de una opción

/// Cómo se llaman las dos respuestas de una opción en pantalla.
enum AccessibilityKind {
  /// Nivel de independencia: Avanzado / Básico.
  ability('Avanzado', 'Básico'),

  /// Resto de opciones: Sí / No.
  yesNo('Sí', 'No');

  /// Texto de la respuesta afirmativa (la API lo guarda como `true`).
  final String yesLabel;

  /// Texto de la respuesta negativa (la API lo guarda como `false`).
  final String noLabel;

  const AccessibilityKind(this.yesLabel, this.noLabel);
}

/// Valor elegido en pantalla para una opción de accesibilidad.
enum AccessibilityValue {
  /// Solo existe en la app: la persona todavía no ha elegido. No se puede
  /// enviar a la API, por eso la pantalla no deja continuar con "Vacío".
  empty,

  /// Respuesta afirmativa: la API lo guarda como `true`.
  yes,

  /// Respuesta negativa: la API lo guarda como `false`.
  no;

  /// Texto que se muestra en el desplegable, según el tipo de opción.
  String labelFor(AccessibilityKind kind) => switch (this) {
    AccessibilityValue.empty => 'Elegir...',
    AccessibilityValue.yes => kind.yesLabel,
    AccessibilityValue.no => kind.noLabel,
  };

  /// Valor que se envía a la API (null si todavía está en "Vacío").
  bool? get apiValue => switch (this) {
    AccessibilityValue.empty => null,
    AccessibilityValue.yes => true,
    AccessibilityValue.no => false,
  };

  /// Convierte el valor que devuelve la API en un valor de pantalla.
  static AccessibilityValue fromApi(bool? value) {
    if (value == null) return AccessibilityValue.empty;
    return value ? AccessibilityValue.yes : AccessibilityValue.no;
  }
}

// endregion

// region Definición de las opciones

/// Una opción: cómo se llama en la API, cómo se muestra y qué hace. Se usa para
/// los dos grupos (accesibilidad y personalización).
class AccessibilityOption {
  /// Nombre del campo dentro de su objeto de la API ("independencia").
  final String key;

  /// Texto que se muestra en pantalla ("Nivel de independencia").
  final String label;

  /// Explicación breve de qué hace esta opción.
  final String description;

  /// true si la API ya admite este campo. Mientras sea false, la opción se
  /// muestra y se exige en pantalla, pero NO se envía (la API aún no la
  /// conoce). Cuando el backend la añada, basta con ponerlo a true.
  final bool inApi;

  /// Cómo se llaman las respuestas: Avanzado / Básico o Sí / No.
  final AccessibilityKind kind;

  /// Qué significa elegir la respuesta afirmativa (opcional). Si existe, la
  /// pantalla lo explica junto a la opción, para elegir con conocimiento.
  final String? yesHelp;

  /// Qué significa elegir la respuesta negativa (opcional).
  final String? noHelp;

  /// Define una opción con su clave, etiqueta y comportamiento.
  const AccessibilityOption({
    required this.key,
    required this.label,
    required this.description,
    this.inApi = false,
    this.kind = AccessibilityKind.yesNo,
    this.yesHelp,
    this.noHelp,
  });
}

/// Accesibilidad (pantalla solo para el personal). Todas obligatorias.
/// Para añadir una nueva basta con una línea aquí.
/// Las claves son las columnas de Opciones_Accesibilidad en la BD, y la API
/// las guarda y devuelve dentro de `opciones_accesibilidad`.
const accessibilityOptions = [
  AccessibilityOption(
    key: 'independencia',
    label: 'Nivel de independencia',
    description: 'Cuánta autonomía tiene el alumno con su agenda.',
    yesHelp: 'Puede crear, editar y descartar sus propias actividades, '
        'y cambiar su personalización.',
    noHelp: 'Solo ve y completa las actividades que le asignan. No puede '
        'crear ni descartar actividades ni cambiar ajustes.',
    inApi: true,
    kind: AccessibilityKind.ability,
  ),
  AccessibilityOption(
    key: 'menos_estimulos',
    label: 'Menos estímulos',
    description: 'Evita que la mascota se mueva y bloquea el confeti al completar tareas.',
    inApi: true,
  ),
  AccessibilityOption(
    key: 'alumno_pictogramas',
    label: 'Alumno con pictogramas',
    description: 'Muestra pictogramas junto al texto en la vista del alumno.',
    inApi: true,
  ),
  AccessibilityOption(
    key: 'contraste_alto',
    label: 'Contraste alto',
    description:
        'Aumenta el contraste visual de la interfaz para facilitar su lectura.',
    inApi: true,
  ),
];

/// Clave del confeti en la API y en la BD (columna Confeti). Si está activado,
/// al completar una tarea sale el confeti; si no, solo el "¡Bien hecho!".
const confettiKey = 'confeti';

/// Clave del tema de color (columna tema, TEXT). Guarda el id de un tema de
/// `appThemes` o `highContrastThemes` (`theme/app_themes.dart`).
const themeKey = 'tema';

/// Clave del tamaño de letra (columna tamano_letra, BOOLEAN): true = letra
/// grande, false = normal.
const largeTextKey = 'tamano_letra';

/// Clave de recordatorios / pantalla de inicio (columna recordatorio, BOOLEAN):
/// true = muestra la pantalla de inicio con recordatorios, false = la oculta.
const remindersKey = 'recordatorio';

/// Cuánto se amplía el texto de toda la app con la letra grande (1.0 = normal).
const largeTextScale = 1.3;

/// Personalización (pantalla a la que también tendrá acceso el alumno).
/// Las claves son las columnas de Opciones_Personalizacion en la BD, y la API
/// las guarda y devuelve dentro de `opciones_personalizacion` (un objeto aparte
/// del de accesibilidad).
const personalizationOptions = [
  AccessibilityOption(
    key: confettiKey,
    label: 'Confeti',
    description: 'Muestra confeti al completar una tarea (no disponible con menos estímulos).',
  ),
  AccessibilityOption(
    key: largeTextKey,
    label: 'Tamaño de letra',
    description: 'Aumenta el tamaño de los textos en la aplicación.',
  ),
  AccessibilityOption(
    key: themeKey,
    label: 'Tema',
    description: 'Cambia la paleta de colores de la aplicación.',
  ),
  AccessibilityOption(
    key: remindersKey,
    label: 'Recordatorios',
    description: 'Muestra la pantalla inicial con los recordatorios y próximas actividades.',
  ),
];

// endregion

// region Conversión desde y hacia JSON

/// Convierte lo elegido en pantalla (por clave de opción) en el JSON de la
/// API, por ejemplo {"independencia": true}. Las opciones en "Vacío" no se
/// incluyen, ni tampoco las que la API todavía no admite (`inApi` en false).
Map<String, dynamic> accessibilityToApi(
  Map<String, AccessibilityValue> values,
) {
  return {
    for (final option in accessibilityOptions)
      if (option.inApi && values[option.key]?.apiValue != null)
        option.key: values[option.key]!.apiValue,
  };
}

// Reparte el mapa de opciones que construyen las pantallas (todas las claves
// juntas) en los dos objetos que espera la API: las claves de personalización
// van a `opciones_personalizacion` y el resto, a `opciones_accesibilidad`.
// Si no, la API ignora lo que llega en el objeto equivocado (por ejemplo, el
// confeti dentro de `opciones_accesibilidad`).
/// Separa las opciones de accesibilidad y personalización en los dos objetos que espera la API.
({Map<String, dynamic> accessibility, Map<String, dynamic> personalization})
splitOptionsForApi(Map<String, dynamic> options) {
  final personalizationKeys = {for (final o in personalizationOptions) o.key};
  final accessibility = <String, dynamic>{};
  final personalization = <String, dynamic>{};

  options.forEach((key, value) {
    final target = personalizationKeys.contains(key)
        ? personalization
        : accessibility;
    target[key] = value;
  });

  return (accessibility: accessibility, personalization: personalization);
}

/// Lee las opciones que devuelve la API (`opciones_accesibilidad`) y las
/// convierte en valores de pantalla, por clave. Si el usuario no tiene
/// opciones guardadas (null), o la API aún no guarda esa opción, sale en
/// "Vacío".
Map<String, AccessibilityValue> accessibilityFromApi(
  Map<String, dynamic>? json,
) {
  return {
    for (final option in accessibilityOptions)
      option.key: AccessibilityValue.fromApi(
        json?[option.key] is bool ? json![option.key] as bool : null,
      ),
  };
}

// endregion

/// Lee las opciones de personalización de lo que devuelve GET /users/{id}.
/// La API las devuelve dentro de `opciones_personalizacion`; por si algún día
/// las pusiera en el otro objeto, también se mira en `opciones_accesibilidad`.
/// Solo salen en el mapa las que vienen con valor y con el tipo correcto.
Map<String, dynamic> personalizationFromApi(Map<String, dynamic>? userJson) {
  final result = <String, dynamic>{};
  for (final group in ['opciones_personalizacion', 'opciones_accesibilidad']) {
    final json = userJson?[group];
    if (json is! Map<String, dynamic>) continue;
    for (final key in [confettiKey, largeTextKey, remindersKey]) {
      final value = json[key];
      if (value is bool) result.putIfAbsent(key, () => value);
    }
    final theme = json[themeKey];
    if (theme is String && theme.isNotEmpty) {
      result.putIfAbsent(themeKey, () => theme);
    }
  }
  return result;
}