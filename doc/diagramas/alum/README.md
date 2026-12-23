# Alumnos y actividades

- [`clases.mmd`](clases.mmd): clases, DTOs, módulos auxiliares y repositorios
  de alumnos y actividades.
- [`listar_actividades.mmd`](listar_actividades.mmd):
  `GET /alum/{id}/act`.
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
- [`consultar_tutores.mmd`](consultar_tutores.mmd):
  `GET /alum/{id}/tutores` (solo administradores).

## Fechas y DTOs de las actividades

`ActivityRequest` y `ActivityResponse` usan:

- `tipo: Option<String>`: solo un administrador puede elegirlo en creación o
  actualización. El resto de usuarios crea actividades `personal` y conserva
  el tipo existente al actualizar.
- `fecha_inicio` y `fecha_fin`: fecha y hora local en ISO 8601
  (`AAAA-MM-DDTHH:MM:SS`), sin zona horaria.
- `descripcion: Option<String>`.
- `planb_id: Option<i64>`: Plan B asociado. Solo un tutor puede asignar un
  Plan B y únicamente uno de los suyos; si no existe o no le pertenece la API
  devuelve `422`. Si el actor no es tutor, se conserva el Plan B actual de la
  actividad al actualizar (el valor enviado se ignora) y al crear se devuelve
  `403` si se intenta enviar uno.
- `pictogramas: Vec<u32>` en el orden en que deben mostrarse.

`ActivityResponse` añade `id` y `completa: bool`. El listado admite los
parámetros de query `fechaInicio` y `fechaFin` (camelCase), con límites
inclusivos; cada filtro se aplica solo si se envía. Un valor inválido produce
`400 Bad Request`.

## Permisos

`ensure_can_access_student` permite acceder al propio alumno, a sus tutores o
a un administrador. Si el alumno no existe devuelve `404`; si el actor es
ajeno, `403`.

En crear, actualizar y eliminar, un actor que sea el propio alumno necesita
tener activada la opción de accesibilidad `independencia`; si no, `403`.
Completar una actividad no requiere independencia. Los tutores no están
sujetos a esa restricción.

`resolve_create_type` fuerza `personal` para no administradores; para
administradores normaliza el tipo y usa `personal` si falta o lo rechaza con
`400` si queda vacío. `resolve_update_type` devuelve `None` para no
administradores (mantiene el tipo actual) y solo normaliza/valida para
administradores.

`map_activity_error` traduce `ActivityTypeNotFound` y `PlanBNotFound` a `422`;
`StudentNotFound`, `ClassNotFound` y `ActivityNotFound` a `404`;
`Database` e `InvalidDateTime` a `500`.

Solo un administrador puede asignar alumnos a tutores mediante `POST /alum` y
consultar los tutores de un alumno mediante `GET /alum/{id}/tutores`.

`ensure_can_assign_plan` comprueba que el actor es tutor y que el Plan B le
pertenece cuando se asigna uno distinto del actual. Al crear una actividad,
cualquier `planb_id` enviado por un alumno o administrador termina en `403`.
Al actualizar, un alumno o administrador conserva el `planb_id` que ya tenía la
actividad; un tutor puede cambiarlo por otro de los suyos (`422` si no existe o
no es suyo).

## Cobertura de las historias

| Historia | Operaciones API relacionadas |
| --- | --- |
| HU-04 / HU-18 | `GET /alum/{id}/act`, con filtro opcional por fechas. |
| HU-05 / HU-20 / HU-32 | `POST` o `POST .../{idAct}` con texto y pictogramas. |
| HU-23 | `POST /alum/{id}/act/{idAct}/completa`. |
| HU-50 / HU-55 | Crear o actualizar tareas; el alumno necesita independencia. |
| HU-51 | `DELETE /alum/{id}/act/{idAct}`; el alumno necesita independencia. |
| HU-54 | `POST /users/{id}/password`; el endpoint existe y aún no tiene pantalla Flutter. |
| Tutores del alumno | `GET /alum/{id}/tutores` para administradores; `GET /alum` y `POST /alum` para la relación tutor-alumno. |
| Plan B en actividades | `POST /alum/{id}/act` y `POST /alum/{id}/act/{idAct}` con `planb_id`, restringido a tutores. |
