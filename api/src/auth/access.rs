//! Comprobaciones de autorización compartidas por los handlers.

use axum::http::StatusCode;

use crate::{AppState, db::auth as repository};

use super::UserRole;

/// Devuelve si el usuario tiene el rol indicado.
pub(crate) async fn has_role(
    state: &AppState,
    user_id: &str,
    role: UserRole,
) -> Result<bool, StatusCode> {
    repository::has_role(&state.pool, user_id, role)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)
}

/// Exige que el usuario tenga el rol indicado.
pub(crate) async fn require_role(
    state: &AppState,
    user_id: &str,
    role: UserRole,
) -> Result<(), StatusCode> {
    if has_role(state, user_id, role).await? {
        Ok(())
    } else {
        Err(StatusCode::FORBIDDEN)
    }
}

/// Exige que el usuario sea administrador.
pub(crate) async fn require_admin(state: &AppState, user_id: &str) -> Result<(), StatusCode> {
    require_role(state, user_id, UserRole::Admin).await
}

/// Exige que el usuario esté registrado como tutor.
pub(crate) async fn require_tutor(state: &AppState, user_id: &str) -> Result<(), StatusCode> {
    let is_tutor: bool = sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Tutor WHERE idTutor = ?)")
        .bind(user_id)
        .fetch_one(&state.pool)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if is_tutor {
        Ok(())
    } else {
        Err(StatusCode::FORBIDDEN)
    }
}
