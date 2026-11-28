// Opciones de un alumno (se eligen al crear su cuenta o al editarlo).
//
// Se dividen en dos grupos, cada uno con su pantalla:
//  - Accesibilidad: la configuran solo el personal (admin, profesor...).
//  - Personalización: la podrá cambiar también el propio alumno.
//
// En la API viven dentro de `opciones_accesibilidad`. OJO: de momento la API
// solo conoce `independencia` (ver `inApi` más abajo).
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
  // Nombre del campo dentro de `opciones_accesibilidad` ("independencia").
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
const accessibilityOptions = [
  // Ya existe en la API.
  AccessibilityOption(
    key: 'independencia',
    label: 'Independencia',
    inApi: true,
    kind: AccessibilityKind.ability,
  ),
  // Los nombres de clave son los de las columnas de Opciones_Accesibilidad
  // en la BD. OJO: la API solo los guardará y devolverá si el backend los
  // añade a `OpcionesAccesibilidad` (en la petición y en la respuesta de
  // GET /users/{id}). Si no, se ignoran y al reabrir salen en "Vacío".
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

// Personalización (pantalla a la que también tendrá acceso el alumno).
// De momento la pantalla solo las enseña, sin control para elegir: se irán
// implementando una a una. Las claves son las columnas de
// Opciones_Personalizacion en la BD (que es otra tabla que la de
// accesibilidad: confirmar con el backend si la API las agrupará en
// `opciones_accesibilidad` o en un objeto aparte). Ojo con los tipos: en la
// BD `tamano_letra` es BOOLEAN y `tema` es TEXT.
const personalizationOptions = [
  AccessibilityOption(key: 'confeti', label: 'Confeti'),
  AccessibilityOption(key: 'tamano_letra', label: 'Tamaño de letra'),
  AccessibilityOption(key: 'tema', label: 'Tema'),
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