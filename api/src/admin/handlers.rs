use axum::{
    Json,
    extract::{Path, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    auth::{backend::Backend, password::hash_password},
    crypto::encrypt,
};

use super::dto::{GetUserResponse, GetUsersResponse, NewUserRequest};
use crate::db::{admin as repository, auth as auth_repository};

/// Añade un usuario a la base de datos.
///
/// # Errores
///
/// Devuelve `401` si no hay una sesión válida y `500` si falla la consulta del
/// rol.
#[utoipa::path(
    post,
    path = "/users",
    request_body = NewUserRequest,
    responses(
        (status = 200),
        (status = 401, description = "Token ausente, inválido o caducado")
    ),
    security(("bearerAuth" = [])),
    tag = "users"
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
        user_data.role,
        user_data.class.as_deref(),
    )
    .await
    .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(())
}

/// Devuelve los usuarios disponibles para la administración.
#[utoipa::path(
    get,
    path = "/users",
    responses(
        (status = 200, body = [GetUsersResponse]),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no es administrador")
    ),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn get_users(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
) -> Result<Json<Vec<GetUsersResponse>>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }

    let users = repository::get_users(&state.pool)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .into_iter()
        .map(|user| {
            Ok(GetUsersResponse {
                id: user.id,
                username: user.username,
                role: user.role,
                class: user.class,
            })
        })
        .collect::<Result<Vec<_>, StatusCode>>()?;

    Ok(Json(users))
}

/// Devuelve un usuario, incluyendo su foto descifrada si existe.
#[utoipa::path(
    get,
    path = "/users/{id}",
    params(("id" = String, Path, description = "Identificador del usuario")),
    responses(
        (status = 200, body = GetUserResponse),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no puede consultar este usuario"),
        (status = 404, description = "Usuario no encontrado")
    ),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn get_user(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
) -> Result<Json<GetUserResponse>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    if !is_admin && user.id != id {
        return Err(StatusCode::FORBIDDEN);
    }

    let user = repository::get_user(&state.pool, &id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .ok_or(StatusCode::NOT_FOUND)?;
    let foto = user
        .foto
        .as_deref()
        .map(|photo| crate::crypto::decrypt(photo, &state.encryption_key))
        .transpose()
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(Json(GetUserResponse {
        id: user.id,
        username: user.username,
        role: user.role,
        class: user.class,
        foto,
    }))
}

pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(create_user))
        .routes(routes!(get_users))
        .routes(routes!(get_user))
}
