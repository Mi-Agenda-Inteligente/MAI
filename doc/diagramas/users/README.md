# Usuarios

- [`clases.md`](clases.md): componentes y operaciones de usuarios.
- [`crear_cuenta.md`](crear_cuenta.md): creación administrativa de usuarios.
- [`consultar_usuarios.md`](consultar_usuarios.md): listado administrativo y
  filtros por nombre de usuario y rol.
- [`consultar_usuario.md`](consultar_usuario.md): consulta individual con foto.
- [`actualizar_usuario.md`](actualizar_usuario.md): modificación de datos.
- [`cambiar_contrasena.md`](cambiar_contrasena.md): cambio de contraseña.
- [`cambiar_rol.md`](cambiar_rol.md): cambio administrativo de rol.
- [`alum.md`](alum.md): gestión de alumnos asignados a un tutor.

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
