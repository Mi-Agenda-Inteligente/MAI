# Actividades (administración) y Plan B

- [`clases.mmd`](clases.mmd): DTOs, handlers, módulos y repositorios de
  actividades administrativas, tipos de actividad y Plan B.
- [`listar_actividades_admin.mmd`](listar_actividades_admin.mmd):
  `GET /act`.
- [`crear_actividad_admin.mmd`](crear_actividad_admin.mmd):
  `POST /act`.
- [`tipos_actividad.mmd`](tipos_actividad.mmd):
  `GET/POST /act/types`, `GET/POST/DELETE /act/types/{id}`.
- [`planb.mmd`](planb.mmd):
  `GET/POST /act/planb`, `GET/POST/DELETE /act/planb/{id}`.

## Reglas actuales

- `GET /act` y `POST /act` son solo para administradores
  (`require_admin`). `GET /act` admite el filtro opcional `tipo`
  (`AdminActivityQuery`). Las actividades se crean sin asignar a ningún alumno
  ni clase (`create_unassigned`).
- `POST /act` normaliza `tipo` con `trim`; si queda vacío devuelve `400`. Un
  tipo inexistente o un `planb_id` inexistente devuelve `422` mediante
  `map_activity_error`. Crea la actividad con `idPlan` opcional y sus
  pictogramas con orden; devuelve `201`.
- `AdminActivityResponse` incluye `id`, `tipo?`, `fecha_inicio`,
  `fecha_fin`, `descripcion?`, `planb_id?` y `pictogramas`.
- Tipos de actividad (`/act/types`): todas las operaciones requieren
  administrador. El `id` se recorta y no puede quedar vacío (`400`).
  Duplicado o tipo en uso al borrar: `409`. Renombrar actualiza en una
  transacción las referencias de las actividades que usaban el tipo anterior.
- Plan B (`/act/planb`): listar, crear, actualizar y eliminar requieren ser
  tutor (`require_tutor`; si no, `403`). `GET /act/planb/{id}` está disponible
  para cualquier usuario autenticado. El nombre se recorta y no puede quedar
  vacío (`400`). `PlanBResponse` incluye `id`, `nombre`, `descripcion` y
  `pictogramas`. Al eliminar un Plan B se pone `Actividad.idPlan = NULL` en
  las actividades que lo usaban, pero las actividades se conservan.
