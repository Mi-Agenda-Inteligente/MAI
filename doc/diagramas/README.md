# Diagramas

La documentación se organiza por área funcional:

- [`api/componentes.puml`](api/componentes.puml): diagrama UML de
  componentes de la API.
- [`auth/`](auth/): autenticación, login, logout, identidad y sesiones
  Bearer.
  - [`clases.md`](auth/clases.md): clases y DTOs de autenticación.
  - [`login.mmd`](auth/login.mmd): creación de una sesión Bearer.
  - [`logout.mmd`](auth/logout.mmd): invalidación de una sesión.
  - [`me.mmd`](auth/me.mmd): consulta del usuario autenticado.
- [`users/`](users/): creación, consulta, actualización y administración de
  usuarios.
  - [`clases.md`](users/clases.md) y [`clases.mmd`](users/clases.mmd):
    clases, DTOs y repositorios de usuarios.
  - [`crear_cuenta.mmd`](users/crear_cuenta.mmd): creación administrativa y
    por profesores.
  - [`consultar_usuarios.mmd`](users/consultar_usuarios.mmd): listado
    administrativo con filtros.
  - [`consultar_usuario.mmd`](users/consultar_usuario.mmd): consulta
    individual con foto y opciones.
  - [`actualizar_usuario.mmd`](users/actualizar_usuario.mmd): modificación de
    datos y opciones.
  - [`cambiar_contrasena.mmd`](users/cambiar_contrasena.mmd): cambio de
    contraseña.
  - [`cambiar_rol.mmd`](users/cambiar_rol.mmd): cambio administrativo de rol.
  - [`alum.mmd`](users/alum.mmd): gestión de alumnos tutorizados.
- [`alum/`](alum/): actividades y tutorías de los alumnos.
  - [`clases.mmd`](alum/clases.mmd): clases y DTOs de alumnos y actividades.
  - [`listar_actividades.mmd`](alum/listar_actividades.mmd): listado con
    filtro opcional por rango de fechas.
  - [`consultar_actividad.mmd`](alum/consultar_actividad.mmd): detalle de una
    actividad.
  - [`crear_actividad.mmd`](alum/crear_actividad.mmd): alta de actividades.
  - [`actualizar_actividad.mmd`](alum/actualizar_actividad.mmd): modificación
    de actividades.
  - [`completar_actividad.mmd`](alum/completar_actividad.mmd): cambio del
    estado de compleción.
  - [`eliminar_actividad.mmd`](alum/eliminar_actividad.mmd): borrado de
    actividades.
  - [`consultar_alumnos.mmd`](alum/consultar_alumnos.mmd): alumnos de un
    tutor.
  - [`asignar_alumno.mmd`](alum/asignar_alumno.mmd): asignación de un alumno
    a un tutor.
