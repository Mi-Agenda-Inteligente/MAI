//! Manejadores HTTP de autenticación.

use axum::{Json, extract::State, http::StatusCode};
use axum_login::AuthSession;
use axum_login_bearer::BearerTokenSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use super::{
    backend::Backend,
    dto::{Credentials, LoginResponse, MeResponse},
};
use crate::{AppState, db::auth as repository};

/// Router con las rutas de autenticación y su documentación OpenAPI.
///
/// # Ejemplos
///
/// La aplicación principal incorpora este router al `OpenApiRouter` general;
/// después `build_app` añade el middleware de sesiones:
///
/// ```no_run
/// use utoipa_axum::router::OpenApiRouter;
/// use api::AppState;
///
/// let app = OpenApiRouter::<AppState>::new()
///     .merge(api::auth::handlers::router());
/// let _app = app;
/// ```
pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(login))
        .routes(routes!(logout))
        .routes(routes!(me))
}

/// Inicio de sesión
///
/// Autentica las credenciales recibidas y devuelve un token Bearer para las
/// siguientes peticiones.
///
/// # Errores
///
/// Devuelve `401` si las credenciales no son válidas y `500` si falla la
/// persistencia de la sesión.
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
    mut auth_session: AuthSession<Backend>,
    bearer_session: BearerTokenSession,
    Json(credentials): Json<Credentials>,
) -> Result<Json<LoginResponse>, StatusCode> {
    let user = auth_session
        .authenticate(credentials)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .ok_or(StatusCode::UNAUTHORIZED)?;

    auth_session
        .login(&user)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    bearer_session
        .save()
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(Json(LoginResponse {
        token: bearer_session
            .encode_token()
            .ok_or(StatusCode::INTERNAL_SERVER_ERROR)?,
        token_type: "Bearer".to_owned(),
    }))
}

/// Cierre de sesión
///
/// Invalida la sesión asociada al token autenticado.
///
/// # Errores
///
/// Devuelve `500` si no puede eliminarse la sesión.
#[utoipa::path(
    post,
    path = "/auth/logout",
    responses(
        (status = 204, description = "Sesión cerrada")
    ),
    security(("bearerAuth" = [])),
    tag = "auth"
)]
pub async fn logout(mut auth_session: AuthSession<Backend>) -> Result<StatusCode, StatusCode> {
    auth_session
        .logout()
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    Ok(StatusCode::NO_CONTENT)
}

/// Usuario autenticado
///
/// Devuelve la identidad del usuario y si tiene permisos de administrador.
///
/// # Errores
///
/// Devuelve `401` si no hay una sesión válida y `500` si falla la consulta del
/// rol.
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
pub async fn me(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
) -> Result<Json<MeResponse>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = repository::has_role(&state.pool, &user.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(Json(MeResponse {
        id: user.id,
        username: user.username,
        is_admin,
    }))
}
