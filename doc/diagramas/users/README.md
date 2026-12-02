# Usuarios

- [`clases.md`](clases.md): componentes, DTOs y repositorios de usuarios.
- [`clases.mmd`](clases.mmd): versión Mermaid del diagrama de clases.
- [`crear_cuenta.mmd`](crear_cuenta.mmd): creación administrativa y por
  profesores.
- [`consultar_usuarios.mmd`](consultar_usuarios.mmd): listado administrativo y
  filtros por nombre de usuario y rol.
- [`consultar_usuario.mmd`](consultar_usuario.mmd): consulta individual con
  foto y opciones.
- [`actualizar_usuario.mmd`](actualizar_usuario.mmd): modificación de datos y
  opciones.
- [`cambiar_contrasena.mmd`](cambiar_contrasena.mmd): cambio de contraseña.
- [`cambiar_rol.mmd`](cambiar_rol.mmd): cambio administrativo de rol.
- [`alum.mmd`](alum.mmd): gestión de alumnos asignados a un tutor.

## Permisos

- `POST /users`: administradores con cualquier rol; profesores solo con rol
  `Alumno`, que queda asignado automáticamente a su tutoría.
- `GET /users`: solo administradores.
- `GET /users/{id}`: el propio usuario, un administrador o un tutor del alumno.
- `POST /users/{id}`: administradores, el propio usuario (salvo alumnos), los
  tutores sobre sus alumnos y los alumnos solo sobre sus opciones de
  personalización.
- `POST /users/{id}/role`: solo administradores y sin dejar el sistema sin
  administradores.

Las opciones de accesibilidad y personalización solo se guardan para alumnos.
Los usuarios nuevos reciben opciones por defecto si no se envían.

## Listado de usuarios

`GET /users` requiere autenticación de administrador. El nombre de usuario y
el rol se envían como parámetros opcionales del *query string*:

| Parámetro | Descripción |
| --- | --- |
| `username` | Coincidencia parcial del nombre de usuario. |
| `role` | Rol exacto: `Admin`, `Alumno`, `Profesor` o `Familiar`. |

Los parámetros se pueden combinar. Por ejemplo:

```text
GET /users?username=student&role=Alumno
```

## Cobertura de las historias nuevas

| Historia | Operaciones API relacionadas |
| --- | --- |
| HU-44 | `POST /users/{id}`, `POST /users/{id}/role` y consulta previa por `GET /users/{id}`. |
| HU-47 | `GET /users/{id}` y `POST /users/{id}` con `opciones_accesibilidad` y `opciones_personalizacion`. |
| HU-54 | `POST /users/{id}/password`; el usuario puede cambiarse su propia contraseña y el administrador puede cambiar la de otro usuario. |
