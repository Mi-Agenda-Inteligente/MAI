//! Handlers HTTP de autenticación.

use axum::{Json, http::StatusCode};
use axum_login::AuthSession as AxumAuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use super::{
    backend::Backend,
    model::{Credentials, MeResponse},
};

/// Alias para no repetir el genérico en cada handler.
pub type AuthSession = AxumAuthSession<Backend>;

/// Router con las rutas de autenticación y su documentación OpenAPI.
pub fn router() -> OpenApiRouter {
    OpenApiRouter::new()
        .routes(routes!(login))
        .routes(routes!(logout))
        .routes(routes!(me))
}

/// Inicia sesión y crea la cookie de sesión.
#[utoipa::path(
    post,
    path = "/auth/login",
    request_body = Credentials,
    responses(
        (status = 200, description = "Sesión iniciada"),
        (status = 401, description = "Credenciales inválidas")
    ),
    tag = "auth"
)]
pub async fn login(
    mut auth_session: AuthSession,
    Json(credentials): Json<Credentials>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session
        .authenticate(credentials)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .ok_or(StatusCode::UNAUTHORIZED)?;

    auth_session
        .login(&user)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(StatusCode::OK)
}

/// Cierra la sesión actual.
#[utoipa::path(
    post,
    path = "/auth/logout",
    responses(
        (status = 204, description = "Sesión cerrada")
    ),
    security(("session_auth" = [])),
    tag = "auth"
)]
pub async fn logout(mut auth_session: AuthSession) -> Result<StatusCode, StatusCode> {
    auth_session
        .logout()
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(StatusCode::NO_CONTENT)
}

/// Devuelve el usuario autenticado de la sesión actual.
#[utoipa::path(
    get,
    path = "/auth/me",
    responses(
        (status = 200, body = MeResponse),
        (status = 401, description = "No autenticado")
    ),
    security(("session_auth" = [])),
    tag = "auth"
)]
pub async fn me(auth_session: AuthSession) -> Result<Json<MeResponse>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;

    Ok(Json(MeResponse {
        id: user.id,
        username: user.username,
    }))
}
