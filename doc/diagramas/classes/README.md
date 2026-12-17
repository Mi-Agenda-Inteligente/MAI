# Clases y actividades de clase

- [`clases.mmd`](clases.mmd): DTOs, handlers, módulos y repositorio de clases
  y de actividades asociadas a clases.
- [`gestion_clases.mmd`](gestion_clases.mmd): `GET/POST /class`,
  `GET/PATCH/PUT/DELETE /class/{id}` y
  `GET/POST/DELETE /class/{id}/prof` y `/class/{id}/alum`.
- [`actividades_clase.mmd`](actividades_clase.mmd):
  `GET/POST /class/{id}/act`, `GET/POST/DELETE /class/{id}/act/{idAct}`.

## Reglas actuales

- `GET /class`: administradores y usuarios que no son profesores reciben
  todas las clases; los profesores solo aquellas a las que pertenecen.
- `GET /class/{id}` y miembros (`/prof`, `/alum`): administradores o
  profesores de la clase; otro rol recibe `403`. Clase inexistente `404`.
- Altas y bajas de miembros (`POST/DELETE /class/{id}/prof` y `/alum`):
  solo administradores, en lote y validadas antes de guardar. Usuario con rol
  incorrecto `422`; clase o usuario inexistente `404`.
- Crear, renombrar (`PATCH` y `PUT`) y eliminar clases: solo administradores.
  El nombre se recorta y no puede quedar vacío (`400`); duplicado o violación
  de unicidad `409`; clase inexistente `404`.
- Actividades de clase: lectura permitida a administradores, profesores de la
  clase y alumnos de la clase; escritura solo a administradores y profesores de
  la clase (`403` para alumnos). La clase debe existir (`404`). Las escrituras
  no comprueban independencia. Se aplican `resolve_create_type`,
  `resolve_update_type` y `map_activity_error`: tipo inexistente o Plan B
  inexistente `422`; actividad/clase/alumno inexistente `404`. El listado
  admite `fechaInicio` y `fechaFin` opcionales e inclusivos.
