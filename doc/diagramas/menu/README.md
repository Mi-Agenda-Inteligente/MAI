# Menús entregados

- [`clases.mmd`](clases.mmd): DTOs, handlers, acceso y repositorio.
- [`entregados.mmd`](entregados.mmd): `GET /act/menu` y
  `POST /act/menu/{id_alum}`.

## Reglas actuales

- Ambos endpoints requieren `ensure_menu_access`: administrador o alumno con
  alguna actividad de tipo `menu`; otro usuario recibe `403`.
- `GET /act/menu` admite `clase` (id) opcional y devuelve
  `{id_alum, entregado?, alias}`; `entregado` es `null` si no hay registro.
- `POST /act/menu/{id_alum}` recibe `{entregado: bool}`. Un cuerpo sin
  `entregado` o con JSON inválido produce `422` (extracción de Axum); alumno
  inexistente `404`; éxito `204`. Crea o actualiza `Menu_entregado`.
