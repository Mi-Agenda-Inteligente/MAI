# Comedor (menús de alumnos y tipos de menú)

- [`clases.mmd`](clases.mmd): DTOs, handlers, control de acceso y repositorios
  de menús de alumnos y tipos de menú.
- [`menus_alumnos.mmd`](menus_alumnos.mmd): `GET /act/comedor` y
  `POST /act/comedor/{id_alum}`.
- [`tipos_menu.mmd`](tipos_menu.mmd):
  `GET/POST /act/menu/types`, `POST/DELETE /act/menu/types/{id}`.

## Reglas actuales

- `GET /act/comedor` y `POST /act/comedor/{id_alum}` requieren
  `ensure_comedor_access`: administrador o alumno con alguna actividad de tipo
  `comedor`; otro usuario recibe `403`. El listado es público para ese acceso,
  admite `clase` (id entero) opcional y devuelve `{id_alum, id_menu?, alias}`
  con alias o username del alumno.
- `POST /act/comedor/{id_alum}` recibe `{id_menu}`: si el identificador queda
  vacío tras `trim`, `400`; alumno inexistente `404`; tipo inexistente `422`;
  éxito `204`. Sustituye el menú previo del alumno.
- `GET /act/menu/types` no requiere autenticación (público). El resto de
  operaciones de tipos de menú requieren administrador. El `id` se recorta y
  no puede quedar vacío (`400`); duplicado o tipo en uso al eliminar `409`;
  inexistente `404`. Crear devuelve `201`; renombrar actualiza las asignaciones
  de alumnos en la misma transacción y devuelve `204`; eliminar devuelve `204`.
