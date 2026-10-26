//! Handlers HTTP de autenticación.

use axum::{
    Json,
    extract::State,
    http::{HeaderMap, StatusCode},
};
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::state::AppState;

use super::{
    extract::bearer_token,
    model::{Credentials, CurrentUser, LoginResponse, MeResponse},
    password::verify_password,
    repository,
};

/// Router con las rutas de autenticación y su documentación OpenAPI.
pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(login))
        .routes(routes!(logout))
        .routes(routes!(me))
}

/// Verifica las credenciales y crea una sesión.
#[utoipa::path(
    post,
    path = "/auth/login",
    request_body = Credentials,
    responses(
        (status = 200, body = LoginResponse, description = "Sesión creada"),
        (status = 401, description = "Credenciales inválidas")
    ),
    tag = "auth"
)]
pub async fn login(
    State(state): State<AppState>,
    Json(credentials): Json<Credentials>,
) -> Result<Json<LoginResponse>, StatusCode> {
    let user = repository::find_by_username(&state.pool, &credentials.username)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .filter(|user| verify_password(&credentials.password, &user.password_hash))
        .ok_or(StatusCode::UNAUTHORIZED)?;

    let session = state
        .sessions
        .create(user.id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(Json(LoginResponse {
        token: session.token,
        token_type: "Bearer".to_owned(),
        expires_in: session.expires_in,
    }))
}

/// Cierra la sesión del token enviado.
#[utoipa::path(
    post,
    path = "/auth/logout",
    responses(
        (status = 204, description = "Sesión cerrada")
    ),
    security(("bearer_auth" = [])),
    tag = "auth"
)]
pub async fn logout(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<StatusCode, StatusCode> {
    if let Some(token) = bearer_token(&headers) {
        state
            .sessions
            .delete(token)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    }

    Ok(StatusCode::NO_CONTENT)
}

/// Devuelve el usuario autenticado según el token.
#[utoipa::path(
    get,
    path = "/auth/me",
    responses(
        (status = 200, body = MeResponse),
        (status = 401, description = "Token ausente, inválido o caducado")
    ),
    security(("bearer_auth" = [])),
    tag = "auth"
)]
pub async fn me(CurrentUser { id, username }: CurrentUser) -> Json<MeResponse> {
    Json(MeResponse { id, username })
}
