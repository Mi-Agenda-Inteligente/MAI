use axum::{Json, extract::State, http::StatusCode};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    auth::{backend::Backend, password::hash_password},
    crypto::encrypt,
};

use super::dto::NewUserRequest;
use crate::db::{admin as repository, auth as auth_repository};

/// Añade un usuario a la base de datos.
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
    State(state): State<AppState>,
    Json(mut user_data): Json<NewUserRequest>,
) -> Result<(), StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }

    user_data.password = hash_password(&user_data.password).map_err(|_| StatusCode::BAD_REQUEST)?;
    let encrypted_photo = user_data
        .foto
        .as_deref()
        .map(|photo| encrypt(photo, &state.encryption_key))
        .transpose()
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    repository::create_user(
        &state.pool,
        &user_data.username,
        &user_data.password,
        encrypted_photo,
    )
    .await
    .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(())
}
pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new().routes(routes!(create_user))
}
