# Usuarios

- [`clases.md`](clases.md) y [`clases.mmd`](clases.mmd): clases, DTOs,
  repositorios y permisos de usuarios.
- [`crear_cuenta.mmd`](crear_cuenta.mmd): `POST /users`.
- [`consultar_usuarios.mmd`](consultar_usuarios.mmd): `GET /users` con filtros.
- [`consultar_usuario.mmd`](consultar_usuario.mmd): `GET /users/{id}`.
- [`actualizar_usuario.mmd`](actualizar_usuario.mmd): `POST /users/{id}`.
- [`cambiar_contrasena.mmd`](cambiar_contrasena.mmd):
  `POST /users/{id}/password`.
- [`cambiar_rol.mmd`](cambiar_rol.mmd): `POST /users/{id}/role`.
- [`eliminar_usuario.mmd`](eliminar_usuario.mmd): `DELETE /users/{id}`.
- [`clases_usuario.mmd`](clases_usuario.mmd):
  `POST/DELETE /users/{id}/classes` y
  `POST/DELETE /users/{id}/classes/{class_id}`.
- [`alum.mmd`](alum.mmd): gestión de alumnos tutorizados (`GET /alum` y
  `POST /alum`). La consulta de tutores de un alumno
  (`GET /alum/{id}/tutores`) se documenta en
  [`../alum/consultar_tutores.mmd`](../alum/consultar_tutores.mmd).

Todos los endpoints responden `401` si falta un token válido. El detalle de
permisos, DTOs y errores está en [`clases.md`](clases.md).

## DTOs actuales

`GetUsersResponse` y `GetUserResponse` devuelven `classes: Vec<String>`.
`UpdateUserRequest` solo admite `username`, `foto`,
`opciones_accesibilidad` y `opciones_personalizacion` (con
`deny_unknown_fields`). Los nombres de campos usan `snake_case`; las fotos
viajan en Base64 y se cifran antes de guardarlas.

## Cobertura de las historias

| Historia | Operaciones API relacionadas |
| --- | --- |
| HU-38 | `POST /users` |
| HU-40 / HU-44 / HU-56 | `GET /users/{id}`, `POST /users/{id}`, `POST /users/{id}/role` |
| HU-43 | `GET /users`, `POST /alum`, `GET /alum` |
| HU-47 | `GET /users/{id}` y `POST /users/{id}` con `opciones_accesibilidad` y `opciones_personalizacion` |
| HU-54 | `POST /users/{id}/password` |
