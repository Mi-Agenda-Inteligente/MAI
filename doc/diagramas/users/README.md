# Usuarios

- [`clases.md`](clases.md): componentes y operaciones de usuarios.
- [`crear_cuenta.mmd`](crear_cuenta.mmd): creación administrativa de usuarios.
- [`consultar_usuarios.mmd`](consultar_usuarios.mmd): listado administrativo y
  filtros por nombre de usuario y rol.
- [`consultar_usuario.mmd`](consultar_usuario.mmd): consulta individual con foto.
- [`actualizar_usuario.mmd`](actualizar_usuario.mmd): modificación de datos.
- [`cambiar_contrasena.mmd`](cambiar_contrasena.mmd): cambio de contraseña.
- [`cambiar_rol.mmd`](cambiar_rol.mmd): cambio administrativo de rol.
- [`alum.mmd`](alum.mmd): gestión de alumnos asignados a un tutor.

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
