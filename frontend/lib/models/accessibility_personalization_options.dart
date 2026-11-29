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
// valores: Vacío y dos más. Según la opción, son Capaz / No capaz
// (independencia) o Sí / No (el resto); ver `AccessibilityKind`.

// region Valor de una opción

// Cómo se llaman las dos respuestas de una opción en pantalla.
enum AccessibilityKind {
  // Independencia: Capaz / No capaz.
  ability('Capaz', 'No capaz'),

  // Resto de opciones: Sí / No.
  yesNo('Sí', 'No');

  // Texto de la respuesta afirmativa (la API lo guarda como `true`).
  final String yesLabel;

  // Texto de la respuesta negativa (la API lo guarda como `false`).
  final String noLabel;

  const AccessibilityKind(this.yesLabel, this.noLabel);
}

enum AccessibilityValue {
  // Solo existe en la app: la persona todavía no ha elegido. No se puede
  // enviar a la API, por eso la pantalla no deja continuar con "Vacío".
  empty,

  // Respuesta afirmativa: la API lo guarda como `true`.
  yes,

  // Respuesta negativa: la API lo guarda como `false`.
  no;

  // Texto que se muestra en el desplegable, según el tipo de opción.
  String labelFor(AccessibilityKind kind) => switch (this) {
    AccessibilityValue.empty => 'Vacío',
    AccessibilityValue.yes => kind.yesLabel,
    AccessibilityValue.no => kind.noLabel,
  };

  // Valor que se envía a la API (null si todavía está en "Vacío").
  bool? get apiValue => switch (this) {
    AccessibilityValue.empty => null,
    AccessibilityValue.yes => true,
    AccessibilityValue.no => false,
  };

  // Convierte el valor que devuelve la API en un valor de pantalla.
  static AccessibilityValue fromApi(bool? value) {
    if (value == null) return AccessibilityValue.empty;
    return value ? AccessibilityValue.yes : AccessibilityValue.no;
  }
}

// endregion

// region Definición de las opciones

// Una opción: cómo se llama en la API y cómo se muestra. Se usa para los dos
// grupos (accesibilidad y personalización).
class AccessibilityOption {
  // Nombre del campo dentro de su objeto de la API ("independencia").
  final String key;

  // Texto que se muestra en pantalla ("Independencia").
  final String label;

  // true si la API ya admite este campo. Mientras sea false, la opción se
  // muestra y se exige en pantalla, pero NO se envía (la API aún no la
  // conoce). Cuando el backend la añada, basta con ponerlo a true.
  final bool inApi;

  // Cómo se llaman las respuestas: Capaz / No capaz o Sí / No.
  final AccessibilityKind kind;

  const AccessibilityOption({
    required this.key,
    required this.label,
    this.inApi = false,
    this.kind = AccessibilityKind.yesNo,
  });
}

// Accesibilidad (pantalla solo para el personal). Todas obligatorias.
// Para añadir una nueva basta con una línea aquí.
// Las claves son las columnas de Opciones_Accesibilidad en la BD, y la API
// las guarda y devuelve dentro de `opciones_accesibilidad`.
const accessibilityOptions = [
  AccessibilityOption(
    key: 'independencia',
    label: 'Independencia',
    inApi: true,
    kind: AccessibilityKind.ability,
  ),
  AccessibilityOption(
    key: 'menos_estimulos',
    label: 'Menos estímulos',
    inApi: true,
  ),
  AccessibilityOption(
    key: 'alumno_pictogramas',
    label: 'Alumno con pictogramas',
    inApi: true,
  ),
  AccessibilityOption(
    key: 'alumno_texto',
    label: 'Alumno con texto',
    inApi: true,
  ),
  AccessibilityOption(
    key: 'contraste_alto',
    label: 'Contraste alto',
    inApi: true,
  ),
  AccessibilityOption(
    key: 'transiciones_lentas',
    label: 'Transiciones lentas',
    inApi: true,
  ),
];

// Clave del confeti en la API y en la BD (columna Confeti). Si está activado,
// al completar una tarea sale el confeti; si no, solo el "¡Bien hecho!".
const confettiKey = 'confeti';

// Clave del tema de color (columna tema, TEXT). Guarda el id de un tema de
// `appThemes` (theme/app_themes.dart), por ejemplo "azul".
const themeKey = 'tema';

// Clave del tamaño de letra (columna tamano_letra, BOOLEAN): true = letra
// grande, false = normal.
const largeTextKey = 'tamano_letra';

// Cuánto se amplía el texto de toda la app con la letra grande (1.0 = normal).
const largeTextScale = 1.3;

// Personalización (pantalla a la que también tendrá acceso el alumno).
// De momento se pueden elegir el confeti, el tamaño de letra y el tema; el
// resto la pantalla solo las enseña: se irán implementando una a una. Las
// claves son las columnas de
// Opciones_Personalizacion en la BD, y la API las guarda y devuelve dentro de
// `opciones_personalizacion` (un objeto aparte del de accesibilidad). Ojo con
// los tipos: en la BD `tamano_letra` es BOOLEAN y `tema` es TEXT.
const personalizationOptions = [
  AccessibilityOption(key: confettiKey, label: 'Confeti'),
  AccessibilityOption(key: largeTextKey, label: 'Tamaño de letra'),
  AccessibilityOption(key: themeKey, label: 'Tema'),
  AccessibilityOption(key: 'recordatorio', label: 'Recordatorios'),
];

// endregion

// region Conversión desde y hacia JSON

// Convierte lo elegido en pantalla (por clave de opción) en el JSON de la
// API, por ejemplo {"independencia": true}. Las opciones en "Vacío" no se
// incluyen, ni tampoco las que la API todavía no admite (`inApi` en false).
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
({Map<String, dynamic> accessibility, Map<String, dynamic> personalization})
splitOptionsForApi(Map<String, dynamic> options) {
  final personalizationKeys = {for (final o in personalizationOptions) o.key};
  final accessibility = <String, dynamic>{};
  final personalization = <String, dynamic>{};

  options.forEach((key, value) {
    final target =
    personalizationKeys.contains(key) ? personalization : accessibility;
    target[key] = value;
  });

  return (accessibility: accessibility, personalization: personalization);
}

// Lee las opciones que devuelve la API (`opciones_accesibilidad`) y las
// convierte en valores de pantalla, por clave. Si el usuario no tiene
// opciones guardadas (null), o la API aún no guarda esa opción, sale en
// "Vacío".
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

// Lee las opciones de personalización que se pueden elegir (de momento, el
// confeti, el tamaño de letra y el tema) de lo que devuelve GET /users/{id}.
// La API las devuelve dentro de `opciones_personalizacion`; por si algún día
// las pusiera en el otro objeto, también se mira en `opciones_accesibilidad`.
// Solo salen en el mapa las que vienen con valor y con el tipo correcto:
// confeti y tamaño de letra son true/false y el tema es un texto.
Map<String, dynamic> personalizationFromApi(Map<String, dynamic>? userJson) {
  final result = <String, dynamic>{};
  for (final group in ['opciones_personalizacion', 'opciones_accesibilidad']) {
    final json = userJson?[group];
    if (json is! Map<String, dynamic>) continue;
    for (final key in [confettiKey, largeTextKey]) {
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