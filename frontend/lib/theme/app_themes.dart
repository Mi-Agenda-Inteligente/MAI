import 'package:flutter/material.dart';

// Temas de color predefinidos que puede elegir un alumno (opción de
// personalización "Tema"). Cada uno es un color base: Material genera a partir
// de él todos los colores de la app (ver ThemeController.setSeed).
// Para añadir un tema nuevo basta con una línea en `appThemes`.

class AppThemeOption {
  // Lo que se guarda en la API (columna `tema`, que es texto). No lo cambies
  // una vez en uso: los alumnos que ya lo tengan guardado lo perderían.
  final String id;

  // Nombre que se muestra en pantalla.
  final String label;

  // Color base del tema.
  final Color seed;

  const AppThemeOption(this.id, this.label, this.seed);
}

const appThemes = [
  // El de siempre: es el tema por defecto.
  AppThemeOption('azul', 'Azul', Color(0xFF5B8DB8)),
  AppThemeOption('verde', 'Verde', Color(0xFF4F9D69)),
  AppThemeOption('naranja', 'Naranja', Color(0xFFE08A3C)),
  AppThemeOption('morado', 'Morado', Color(0xFF8E6BBF)),
];

// Tema que se usa si no hay ninguno elegido (o si la API devuelve uno que la
// app no conoce).
final defaultAppTheme = appThemes.first;

// Busca un tema por su id. Si es null o no existe, devuelve el tema por
// defecto, para que un valor raro nunca rompa la app.
AppThemeOption themeById(String? id) {
  return appThemes.firstWhere(
        (t) => t.id == id,
    orElse: () => defaultAppTheme,
  );
}