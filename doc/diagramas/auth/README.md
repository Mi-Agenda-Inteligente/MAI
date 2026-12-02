# Autenticación

- [`clases.md`](clases.md): componentes y DTOs de autenticación.
- [`login.mmd`](login.mmd): creación de una sesión Bearer.
- [`logout.mmd`](logout.mmd): invalidación de una sesión.
- [`me.mmd`](me.mmd): consulta del usuario autenticado y de su rol de
  administrador.

Las rutas protegidas esperan `Authorization: Bearer <token>`. El token es
opaco y la sesión caduca tras una hora de inactividad. `POST /auth/logout` no
exige un token válido: si la sesión ya no existe responde igualmente `204`.
