use axum::{
    Json,
    extract::{Path, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    auth::{UserRole, backend::Backend},
    db::{auth as auth_repository, classes as repository},
};

use super::dto::{ClassRequest, ClassResponse};

fn response(class: repository::ClassRecord) -> ClassResponse {
    ClassResponse {
        id: class.id,
        nombre: class.nombre,
    }
}

fn map_db_error(error: repository::ClassDbError) -> StatusCode {
    match error {
        repository::ClassDbError::NotFound => StatusCode::NOT_FOUND,
        repository::ClassDbError::UnsupportedRole => StatusCode::UNPROCESSABLE_ENTITY,
        repository::ClassDbError::Database(sqlx::Error::Database(error))
            if error.is_unique_violation() =>
        {
            StatusCode::CONFLICT
        }
        repository::ClassDbError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
    }
}

#[utoipa::path(
    get,
    path = "/class",
    responses(
        (status = 200, body = [ClassResponse]),
        (status = 401),
        (status = 403)
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn list_classes(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
) -> Result<Json<Vec<ClassResponse>>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    let professor_id = if is_admin {
        None
    } else if auth_repository::has_role(&state.pool, &user.id, UserRole::Profesor)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
    {
        Some(user.id.as_str())
    } else {
        return Err(StatusCode::FORBIDDEN);
    };

    let classes = repository::list_classes(&state.pool, professor_id)
        .await
        .map_err(map_db_error)?
        .into_iter()
        .map(response)
        .collect();
    Ok(Json(classes))
}

#[utoipa::path(
    post,
    path = "/class",
    request_body = ClassRequest,
    responses(
        (status = 201, body = ClassResponse),
        (status = 400),
        (status = 401),
        (status = 403),
        (status = 409)
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn create_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Json(request): Json<ClassRequest>,
) -> Result<(StatusCode, Json<ClassResponse>), StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    let nombre = request.nombre.trim();
    if nombre.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    let id = repository::create_class(&state.pool, nombre)
        .await
        .map_err(map_db_error)?;
    Ok((
        StatusCode::CREATED,
        Json(ClassResponse {
            id,
            nombre: nombre.to_owned(),
        }),
    ))
}

#[utoipa::path(
    get,
    path = "/class/{id}",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    responses((status = 200, body = ClassResponse), (status = 401), (status = 403), (status = 404)),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn get_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
) -> Result<Json<ClassResponse>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !is_admin {
        let is_professor = auth_repository::has_role(&state.pool, &user.id, UserRole::Profesor)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
        if !is_professor {
            return Err(StatusCode::FORBIDDEN);
        }
    }

    let class = repository::get_class(&state.pool, id)
        .await
        .map_err(map_db_error)?
        .ok_or(StatusCode::NOT_FOUND)?;
    if !is_admin
        && !repository::professor_belongs_to_class(&state.pool, &user.id, id)
            .await
            .map_err(map_db_error)?
    {
        return Err(StatusCode::FORBIDDEN);
    }
    Ok(Json(response(class)))
}

#[utoipa::path(
    patch,
    path = "/class/{id}",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    request_body = ClassRequest,
    responses((status = 204), (status = 400), (status = 401), (status = 403), (status = 404), (status = 409)),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn rename_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Json(request): Json<ClassRequest>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    rename_class_for_admin(&state, &user.id, id, request).await?;
    Ok(StatusCode::NO_CONTENT)
}

#[utoipa::path(
    put,
    path = "/class/{id}",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    request_body = ClassRequest,
    responses((status = 204), (status = 400), (status = 401), (status = 403), (status = 404), (status = 409)),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn update_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Json(request): Json<ClassRequest>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    rename_class_for_admin(&state, &user.id, id, request).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn rename_class_for_admin(
    state: &AppState,
    user_id: &str,
    id: i64,
    request: ClassRequest,
) -> Result<(), StatusCode> {
    require_admin(state, user_id).await?;
    let nombre = request.nombre.trim();
    if nombre.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    repository::rename_class(&state.pool, id, nombre)
        .await
        .map_err(map_db_error)
}

#[utoipa::path(
    delete,
    path = "/class/{id}",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    responses((status = 204), (status = 401), (status = 403), (status = 404)),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn delete_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    repository::delete_class(&state.pool, id)
        .await
        .map_err(map_db_error)?;
    Ok(StatusCode::NO_CONTENT)
}

async fn require_admin(state: &AppState, user_id: &str) -> Result<(), StatusCode> {
    if auth_repository::has_role(&state.pool, user_id, UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
    {
        Ok(())
    } else {
        Err(StatusCode::FORBIDDEN)
    }
}

pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(list_classes, create_class))
        .routes(routes!(get_class))
        .routes(routes!(rename_class))
        .routes(routes!(update_class))
        .routes(routes!(delete_class))
}
