//! Comprobaciones de acceso para los menús entregados.

use axum::http::StatusCode;

use crate::{
    AppState,
    auth::{UserRole, access::has_role},
    db::activity as repository,
};

/// Comprueba que el actor puede consultar y modificar los menús entregados a
/// alumnos.
///
/// Pueden hacerlo los administradores y los alumnos que tengan asignada alguna
/// actividad del tipo `menu`.
pub(crate) async fn ensure_menu_access(state: &AppState, actor_id: &str) -> Result<(), StatusCode> {
    if has_role(state, actor_id, UserRole::Admin).await? {
        return Ok(());
    }
    if repository::student_has_activity_type(&state.pool, actor_id, "menu")
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
    {
        return Ok(());
    }
    Err(StatusCode::FORBIDDEN)
}
