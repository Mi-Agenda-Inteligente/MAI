use axum::{Json, http::StatusCode, response};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::auth::{backend::Backend, dto::MeResponse};

pub mod dto;
pub mod repository;
/// Añade un usuario a la base de datos. (Sin implementar, todavía no hace nada).
///
/// # Errores
///
/// Devuelve `401` si no hay una sesión válida y `500` si falla la consulta del
/// rol.
#[utoipa::path(
    get,
    path = "/auth/create_user",
    responses(
        (status = 200),
        (status = 401, description = "Token ausente, inválido o caducado")
    ),
    security(("bearerAuth" = [])),
    tag = "auth"
)]
pub async fn create_user(
    auth_session: AuthSession<Backend>,
    Json(user_data): Json<dto::NewUserRequest>,
) -> Result<(), StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_session
        .backend
        .has_role(user.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }

    auth_session
        .backend
        .create_user(user_data)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(())
}
pub fn router() -> OpenApiRouter<()> {
    OpenApiRouter::new().routes(routes!(create_user))
}
