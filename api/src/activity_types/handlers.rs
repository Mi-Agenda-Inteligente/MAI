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
    db::{activity_types as repository, auth as auth_repository},
};

use super::dto::{ActivityTypeRequest, ActivityTypeResponse};

fn response(activity_type: repository::ActivityTypeRecord) -> ActivityTypeResponse {
    ActivityTypeResponse {
        id: activity_type.id,
    }
}

fn map_db_error(error: repository::ActivityTypeDbError) -> StatusCode {
    match error {
        repository::ActivityTypeDbError::NotFound => StatusCode::NOT_FOUND,
        repository::ActivityTypeDbError::AlreadyExists => StatusCode::CONFLICT,
        repository::ActivityTypeDbError::InUse => StatusCode::CONFLICT,
        repository::ActivityTypeDbError::Database(sqlx::Error::Database(error))
            if error.is_unique_violation() =>
        {
            StatusCode::CONFLICT
        }
        repository::ActivityTypeDbError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
    }
}

#[utoipa::path(
    get,
    path = "/activity-types",
    summary = "Listar tipos de actividad",
    description = "Devuelve todos los tipos de actividad ordenados por identificador. Solo los administradores pueden consultarlos.",
    responses(
        (status = 200, body = [ActivityTypeResponse], description = "Listado de tipos de actividad"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador")
    ),
    security(("bearerAuth" = [])),
    tag = "activity-types"
)]
/// Lista todos los tipos de actividad.
///
/// Solo los administradores pueden consultar los tipos de actividad.
pub async fn list_activity_types(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
) -> Result<Json<Vec<ActivityTypeResponse>>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;

    let activity_types = repository::list_activity_types(&state.pool)
        .await
        .map_err(map_db_error)?
        .into_iter()
        .map(response)
        .collect();
    Ok(Json(activity_types))
}

#[utoipa::path(
    post,
    path = "/activity-types",
    summary = "Crear tipo de actividad",
    description = "Crea un tipo de actividad con el identificador indicado. Solo los administradores pueden crear tipos; el identificador debe ser no vacío y único.",
    request_body = ActivityTypeRequest,
    responses(
        (status = 201, body = ActivityTypeResponse, description = "Tipo de actividad creado"),
        (status = 400, description = "El identificador está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 409, description = "Ya existe un tipo de actividad con ese identificador")
    ),
    security(("bearerAuth" = [])),
    tag = "activity-types"
)]
/// Crea un tipo de actividad.
///
/// Solo los administradores pueden crear tipos de actividad. El identificador
/// se recorta antes de guardarlo y debe ser no vacío y único.
pub async fn create_activity_type(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Json(request): Json<ActivityTypeRequest>,
) -> Result<(StatusCode, Json<ActivityTypeResponse>), StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    let id = request.id.trim();
    if id.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    repository::create_activity_type(&state.pool, id)
        .await
        .map_err(map_db_error)?;
    Ok((
        StatusCode::CREATED,
        Json(ActivityTypeResponse { id: id.to_owned() }),
    ))
}

#[utoipa::path(
    get,
    path = "/activity-types/{id}",
    summary = "Consultar tipo de actividad",
    description = "Devuelve un tipo de actividad por su identificador. Solo los administradores pueden consultarlo.",
    params(("id" = String, Path, description = "Identificador del tipo de actividad")),
    responses(
        (status = 200, body = ActivityTypeResponse, description = "Tipo de actividad consultado"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe un tipo de actividad con ese identificador")
    ),
    security(("bearerAuth" = [])),
    tag = "activity-types"
)]
/// Consulta un tipo de actividad por su identificador.
///
/// Solo los administradores pueden consultar tipos de actividad. Devuelve
/// `404 Not Found` si el tipo no existe.
pub async fn get_activity_type(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
) -> Result<Json<ActivityTypeResponse>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;

    let activity_type = repository::get_activity_type(&state.pool, &id)
        .await
        .map_err(map_db_error)?
        .ok_or(StatusCode::NOT_FOUND)?;
    Ok(Json(response(activity_type)))
}

#[utoipa::path(
    post,
    path = "/activity-types/{id}",
    summary = "Actualizar tipo de actividad",
    description = "Cambia el identificador de un tipo de actividad. Solo los administradores pueden hacerlo; el identificador nuevo debe ser no vacío y único. Las actividades que usaban el tipo anterior pasan a usar el nuevo.",
    params(("id" = String, Path, description = "Identificador actual del tipo de actividad")),
    request_body = ActivityTypeRequest,
    responses(
        (status = 204, description = "Tipo de actividad actualizado"),
        (status = 400, description = "El identificador está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe un tipo de actividad con ese identificador"),
        (status = 409, description = "Ya existe un tipo de actividad con el identificador nuevo")
    ),
    security(("bearerAuth" = [])),
    tag = "activity-types"
)]
/// Cambia el identificador de un tipo de actividad.
///
/// Solo los administradores pueden actualizar tipos de actividad. Las
/// actividades asociadas al tipo anterior se actualizan en la misma
/// transacción.
pub async fn update_activity_type(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
    Json(request): Json<ActivityTypeRequest>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    update_activity_type_for_admin(&state, &user.id, &id, request).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn update_activity_type_for_admin(
    state: &AppState,
    user_id: &str,
    id: &str,
    request: ActivityTypeRequest,
) -> Result<(), StatusCode> {
    require_admin(state, user_id).await?;
    let new_id = request.id.trim();
    if new_id.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    repository::rename_activity_type(&state.pool, id, new_id)
        .await
        .map_err(map_db_error)
}

#[utoipa::path(
    delete,
    path = "/activity-types/{id}",
    summary = "Eliminar tipo de actividad",
    description = "Elimina un tipo de actividad que no esté siendo usado por ninguna actividad. Solo los administradores pueden hacerlo.",
    params(("id" = String, Path, description = "Identificador del tipo de actividad")),
    responses(
        (status = 204, description = "Tipo de actividad eliminado"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe un tipo de actividad con ese identificador"),
        (status = 409, description = "El tipo de actividad está siendo usado por alguna actividad")
    ),
    security(("bearerAuth" = [])),
    tag = "activity-types"
)]
/// Elimina un tipo de actividad por su identificador.
///
/// Solo los administradores pueden eliminar tipos de actividad y no se puede
/// eliminar uno que esté siendo usado por alguna actividad.
pub async fn delete_activity_type(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;

    repository::delete_activity_type(&state.pool, &id)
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
        .routes(routes!(list_activity_types, create_activity_type))
        .routes(routes!(get_activity_type))
        .routes(routes!(update_activity_type))
        .routes(routes!(delete_activity_type))
}
