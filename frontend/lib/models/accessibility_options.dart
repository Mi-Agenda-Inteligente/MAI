// Opciones de accesibilidad de un alumno (se eligen al crear su cuenta o al
// editarlo).
//
// En la API viven dentro de `opciones_accesibilidad` y, de momento, la única
// opción es `independencia`, que es un booleano. En pantalla se muestra como
// un desplegable con tres valores: Vacío, Capaz y No capaz.

// region Valor de una opción

enum AccessibilityValue {
  // Solo existe en la app: la persona todavía no ha elegido. No se puede
  // enviar a la API, por eso la pantalla no deja continuar con "Vacío".
  empty('Vacío'),

  // La API lo guarda como `true`.
  capable('Capaz'),

  // La API lo guarda como `false`.
  notCapable('No capaz');

  // Texto que se muestra en el desplegable.
  final String label;

  const AccessibilityValue(this.label);

  // Valor que se envía a la API (null si todavía está en "Vacío").
  bool? get apiValue => switch (this) {
    AccessibilityValue.empty => null,
    AccessibilityValue.capable => true,
    AccessibilityValue.notCapable => false,
  };

  // Convierte el valor que devuelve la API en un valor de pantalla.
  static AccessibilityValue fromApi(bool? value) {
    if (value == null) return AccessibilityValue.empty;
    return value ? AccessibilityValue.capable : AccessibilityValue.notCapable;
  }
}

// endregion

// region Definición de las opciones

// Una opción de accesibilidad: cómo se llama en la API y cómo se muestra.
class AccessibilityOption {
  // Nombre del campo dentro de `opciones_accesibilidad` ("independencia").
  final String key;

  // Texto que se muestra en pantalla ("Independencia").
  final String label;

  const AccessibilityOption({required this.key, required this.label});
}

// Opciones que existen hoy. Para añadir una nueva basta con una línea aquí
// (y que la API la admita dentro de `opciones_accesibilidad`). Si la nueva
// opción no fuera un booleano, habría que adaptar `AccessibilityValue`.
const accessibilityOptions = [
  AccessibilityOption(key: 'independencia', label: 'Independencia'),
];

// endregion

// region Conversión desde y hacia JSON

// Convierte lo elegido en pantalla (por clave de opción) en el JSON de la
// API, por ejemplo {"independencia": true}. Las opciones en "Vacío" no se
// incluyen.
Map<String, dynamic> accessibilityToApi(
    Map<String, AccessibilityValue> values,
    ) {
  return {
    for (final option in accessibilityOptions)
      if (values[option.key]?.apiValue != null)
        option.key: values[option.key]!.apiValue,
  };
}

// Lee las opciones que devuelve la API (`opciones_accesibilidad`) y las
// convierte en valores de pantalla, por clave. Si el usuario no tiene
// opciones guardadas (null), todas salen en "Vacío".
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