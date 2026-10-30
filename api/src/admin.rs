use axum::{Json, http::StatusCode};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::auth::{backend::Backend, dto::MeResponse};

mod dto;
/// Devuelve el usuario autenticado asociado al token.
///
/// # Errores
///
/// Devuelve `401` si no hay una sesión válida y `500` si falla la consulta del
/// rol.
#[utoipa::path(
    get,
    path = "/auth/newUser",
    responses(
        (status = 200, body = MeResponse),
        (status = 401, description = "Token ausente, inválido o caducado")
    ),
    security(("bearerAuth" = [])),
    tag = "auth"
)]
pub async fn new_user(auth_session: AuthSession<Backend>) -> Result<Json<MeResponse>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_session
        .backend
        .has_role(user.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }

    Ok(Json(MeResponse {
        id: user.id,
        username: user.username,
        is_admin,
    }))
}
pub fn router() -> OpenApiRouter<()> {
    OpenApiRouter::new().routes(routes!(new_user))
}
