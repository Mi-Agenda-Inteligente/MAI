//! Manejadores HTTP de autenticación.

use axum::{Json, http::StatusCode};
use axum_login::AuthSession;
use axum_login_bearer::BearerTokenSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use super::{
    backend::Backend,
    model::{Credentials, LoginResponse, MeResponse},
};

/// Router con las rutas de autenticación y su documentación OpenAPI.
pub fn router() -> OpenApiRouter<()> {
    OpenApiRouter::new()
        .routes(routes!(login))
        .routes(routes!(logout))
        .routes(routes!(me))
}

/// Inicia sesión.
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
    mut authSession: AuthSession<Backend>,
    bearerSession: BearerTokenSession,
    Json(credentials): Json<Credentials>,
) -> Result<Json<LoginResponse>, StatusCode> {
    let user = authSession
        .authenticate(credentials)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .ok_or(StatusCode::UNAUTHORIZED)?;

    authSession
        .login(&user)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    bearerSession
        .save()
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(Json(LoginResponse {
        token: bearerSession
            .encode_token()
            .ok_or(StatusCode::INTERNAL_SERVER_ERROR)?,
        tokenType: "Bearer".to_owned(),
        expiresIn: 60 * 60,
    }))
}

/// Cierra la sesión del token enviado.
#[utoipa::path(
    post,
    path = "/auth/logout",
    responses(
        (status = 204, description = "Sesión cerrada")
    ),
    security(("bearerAuth" = [])),
    tag = "auth"
)]
pub async fn logout(mut authSession: AuthSession<Backend>) -> Result<StatusCode, StatusCode> {
    authSession
        .logout()
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    Ok(StatusCode::NO_CONTENT)
}

/// Devuelve el usuario autenticado asociado al token.
#[utoipa::path(
    get,
    path = "/auth/me",
    responses(
        (status = 200, body = MeResponse),
        (status = 401, description = "Token ausente, inválido o caducado")
    ),
    security(("bearerAuth" = [])),
    tag = "auth"
)]
pub async fn me(authSession: AuthSession<Backend>) -> Result<Json<MeResponse>, StatusCode> {
    let user = authSession.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let isAdmin = authSession
        .backend
        .isAdmin(user.id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(Json(MeResponse {
        id: user.id,
        username: user.username,
        isAdmin,
    }))
}
