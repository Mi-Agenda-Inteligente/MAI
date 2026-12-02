# Alumnos y actividades

- [`clases.mmd`](clases.mmd): clases y DTOs de alumnos y actividades.
- [`listar_actividades.mmd`](listar_actividades.mmd): `GET /alum/{id}/act`.
- [`consultar_actividad.mmd`](consultar_actividad.mmd):
  `GET /alum/{id}/act/{idAct}`.
- [`crear_actividad.mmd`](crear_actividad.mmd):
  `POST /alum/{id}/act`.
- [`actualizar_actividad.mmd`](actualizar_actividad.mmd):
  `POST /alum/{id}/act/{idAct}`.
- [`completar_actividad.mmd`](completar_actividad.mmd):
  `POST /alum/{id}/act/{idAct}/completa`.
- [`eliminar_actividad.mmd`](eliminar_actividad.mmd):
  `DELETE /alum/{id}/act/{idAct}`.
- [`consultar_alumnos.mmd`](consultar_alumnos.mmd): `GET /alum`.
- [`asignar_alumno.mmd`](asignar_alumno.mmd): `POST /alum`.

## Fechas de las actividades

`ActivityRequest` y `ActivityResponse` usan `fecha_inicio` y `fecha_fin`
como fechas y horas locales en formato ISO 8601
(`AAAA-MM-DDTHH:MM:SS`), sin zona horaria. Ya no se usan los campos
`fecha`, `hora_inicio` y `hora_final`.

El listado admite un filtro opcional por rango con los parámetros de query
`fechaInicio` y `fechaFin`, con límites inclusivos. Cada filtro se aplica solo
si se envía; un valor con formato inválido produce `400 Bad Request`.

## Permisos

El propio alumno o sus tutores pueden consultar, crear, actualizar, completar y
eliminar actividades. El alumno solo puede crear, actualizar y eliminar si
tiene activada la opción de accesibilidad de independencia; completar sus
tareas no requiere independencia. Un alumno o tutor ajeno recibe `403` y un
alumno inexistente `404`.

Solo un administrador puede asignar alumnos a tutores mediante `POST /alum`.

## Cobertura de las historias nuevas

| Historia | Operaciones API relacionadas |
| --- | --- |
| HU-04 / HU-18 | `GET /alum/{id}/act`, con filtro opcional por fechas. |
| HU-05 / HU-20 / HU-32 | `POST` o `POST .../{idAct}` con texto y pictogramas. |
| HU-23 | `POST /alum/{id}/act/{idAct}/completa`. |
| HU-50 / HU-55 | Crear o actualizar tareas; el alumno necesita independencia. |
| HU-51 | `DELETE /alum/{id}/act/{idAct}`; el alumno necesita independencia. |
| HU-54 | `POST /users/{id}/password`; el endpoint existe y aún no tiene pantalla Flutter. |
