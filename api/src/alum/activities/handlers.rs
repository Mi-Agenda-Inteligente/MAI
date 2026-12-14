use axum::extract::{Path, Query};
use axum::{Json, extract::State, http::StatusCode};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    alum::access::{ensure_can_access_student, map_alum_error},
    auth::{UserRole, backend::Backend},
    db::activity::{self, ActivityDbError},
    db::alum,
    db::auth as auth_repository,
};

use super::dto::{ActivityCompletionRequest, ActivityDateQuery, ActivityRequest, ActivityResponse};

/// Listado de actividades de un alumno
///
/// Devuelve todas las actividades asociadas al alumno indicado. Solo puede
/// acceder el propio alumno o uno de sus tutores.
///
/// Se puede filtrar opcionalmente por fecha de inicio y fecha de fin. Los
/// límites son inclusivos y cada filtro se aplica solo si se proporciona.
#[utoipa::path(
    get,
    path = "/alum/{id}/act",
    params(
        ("id" = String, Path, description = "Identificador del alumno"),
        ActivityDateQuery
    ),
    responses(
        (status = 200, body = [ActivityResponse]),
        (status = 401),
        (status = 403),
        (status = 404)
    ),
    security(("bearerAuth" = [])),
    tag = "alum"
)]
pub async fn get_activities(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
    Query(filter): Query<ActivityDateQuery>,
) -> Result<Json<Vec<ActivityResponse>>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_can_access_student(&state, &actor.id, &id).await?;
    Ok(Json(
        activity::list(&state.pool, &id, filter.fecha_inicio, filter.fecha_fin)
            .await
            .map_err(map_activity_error)?,
    ))
}

/// Creación de actividades de un alumno
///
/// Crea y asocia una nueva actividad al alumno indicado. Un tutor puede crear
/// actividades para sus alumnos tutorizados. El propio alumno solo puede
/// crearlas si tiene activada la opción de independencia.
///
/// Solo los administradores pueden elegir el tipo de actividad. Las
/// actividades creadas por tutores o alumnos son siempre de tipo `personal`.
///
/// La actividad se crea sin completar.
#[utoipa::path(
    post,
    path = "/alum/{id}/act",
    params(("id" = String, Path, description = "Identificador del alumno")),
    request_body = ActivityRequest,
    responses(
        (status = 201, body = ActivityResponse),
        (status = 401),
        (status = 403),
        (status = 404)
    ),
    security(("bearerAuth" = [])),
    tag = "alum"
)]
pub async fn create_activity(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
    Json(request): Json<ActivityRequest>,
) -> Result<(StatusCode, Json<ActivityResponse>), StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_can_access_student(&state, &actor.id, &id).await?;
    if actor.id == id {
        let has_independence = alum::has_independence(&state.pool, &id)
            .await
            .map_err(map_alum_error)?;
        if !has_independence {
            return Err(StatusCode::FORBIDDEN);
        }
    }
    let is_admin = auth_repository::has_role(&state.pool, &actor.id, UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    let mut request = request;
    request.tipo = resolve_create_type(request.tipo, is_admin)?;
    let created = activity::create(&state.pool, &id, &request)
        .await
        .map_err(map_activity_error)?;
    Ok((StatusCode::CREATED, Json(created)))
}

/// Detalle de una actividad de un alumno
///
/// Devuelve los datos de la actividad indicada si pertenece al alumno. Solo
/// puede acceder el propio alumno o uno de sus tutores.
#[utoipa::path(
    get,
    path = "/alum/{id}/act/{idAct}",
    params(
        ("id" = String, Path, description = "Identificador del alumno"),
        ("idAct" = i64, Path, description = "Identificador de la actividad")
    ),
    responses(
        (status = 200, body = ActivityResponse),
        (status = 401),
        (status = 403),
        (status = 404)
    ),
    security(("bearerAuth" = [])),
    tag = "alum"
)]
pub async fn get_activity(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path((id, id_act)): Path<(String, i64)>,
) -> Result<Json<ActivityResponse>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_can_access_student(&state, &actor.id, &id).await?;
    Ok(Json(
        activity::get(&state.pool, &id, id_act)
            .await
            .map_err(map_activity_error)?,
    ))
}

/// Actualización de una actividad de un alumno
///
/// Actualiza los datos de una actividad del alumno indicado. Solo puede
/// modificarla el propio alumno o uno de sus tutores.
///
/// Solo los administradores pueden cambiar el tipo de actividad; el resto de
/// usuarios mantiene el tipo que ya tuviera la actividad.
///
/// El estado de compleción solo se cambia con la ruta de compleción.
#[utoipa::path(
    post,
    path = "/alum/{id}/act/{idAct}",
    params(
        ("id" = String, Path, description = "Identificador del alumno"),
        ("idAct" = i64, Path, description = "Identificador de la actividad")
    ),
    request_body = ActivityRequest,
    responses(
        (status = 200, body = ActivityResponse),
        (status = 401),
        (status = 403),
        (status = 404)
    ),
    security(("bearerAuth" = [])),
    tag = "alum"
)]
pub async fn update_activity(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path((id, id_act)): Path<(String, i64)>,
    Json(request): Json<ActivityRequest>,
) -> Result<Json<ActivityResponse>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_can_access_student(&state, &actor.id, &id).await?;
    if actor.id == id {
        let has_independence = alum::has_independence(&state.pool, &id)
            .await
            .map_err(map_alum_error)?;
        if !has_independence {
            return Err(StatusCode::FORBIDDEN);
        }
    }
    let is_admin = auth_repository::has_role(&state.pool, &actor.id, UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    let mut request = request;
    request.tipo = resolve_update_type(request.tipo, is_admin)?;
    Ok(Json(
        activity::update(&state.pool, &id, id_act, &request)
            .await
            .map_err(map_activity_error)?,
    ))
}

/// Compleción de una actividad de un alumno
///
/// Marca la actividad como completada o pendiente. Pueden hacerlo el propio
/// alumno o sus tutores, con la misma comprobación de acceso que la edición.
/// El alumno no necesita tener activada la opción de independencia.
#[utoipa::path(
    post,
    path = "/alum/{id}/act/{idAct}/completa",
    params(
        ("id" = String, Path, description = "Identificador del alumno"),
        ("idAct" = i64, Path, description = "Identificador de la actividad")
    ),
    request_body = ActivityCompletionRequest,
    responses(
        (status = 200, body = ActivityResponse),
        (status = 401),
        (status = 403),
        (status = 404)
    ),
    security(("bearerAuth" = [])),
    tag = "alum"
)]
pub async fn set_activity_completion(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path((id, id_act)): Path<(String, i64)>,
    Json(request): Json<ActivityCompletionRequest>,
) -> Result<Json<ActivityResponse>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_can_access_student(&state, &actor.id, &id).await?;
    Ok(Json(
        activity::set_completion(&state.pool, &id, id_act, request.completa)
            .await
            .map_err(map_activity_error)?,
    ))
}

/// Eliminación de una actividad de un alumno
///
/// Elimina la actividad del alumno indicado. Un tutor puede eliminar actividades
/// de sus alumnos tutorizados. El propio alumno solo puede eliminarlas si tiene
/// activada la opción de independencia.
#[utoipa::path(
    delete,
    path = "/alum/{id}/act/{idAct}",
    params(
        ("id" = String, Path, description = "Identificador del alumno"),
        ("idAct" = i64, Path, description = "Identificador de la actividad")
    ),
    responses(
        (status = 204),
        (status = 401),
        (status = 403),
        (status = 404)
    ),
    security(("bearerAuth" = [])),
    tag = "alum"
)]
pub async fn delete_activity(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path((id, id_act)): Path<(String, i64)>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_can_access_student(&state, &actor.id, &id).await?;
    if actor.id == id {
        let has_independence = alum::has_independence(&state.pool, &id)
            .await
            .map_err(map_alum_error)?;
        if !has_independence {
            return Err(StatusCode::FORBIDDEN);
        }
    }
    activity::delete(&state.pool, &id, id_act)
        .await
        .map_err(map_activity_error)?;
    Ok(StatusCode::NO_CONTENT)
}

fn resolve_create_type(tipo: Option<String>, is_admin: bool) -> Result<Option<String>, StatusCode> {
    if !is_admin {
        return Ok(Some("personal".to_owned()));
    }
    match tipo {
        Some(tipo) => {
            let tipo = tipo.trim();
            if tipo.is_empty() {
                Err(StatusCode::BAD_REQUEST)
            } else {
                Ok(Some(tipo.to_owned()))
            }
        }
        None => Ok(Some("personal".to_owned())),
    }
}

fn resolve_update_type(tipo: Option<String>, is_admin: bool) -> Result<Option<String>, StatusCode> {
    if !is_admin {
        return Ok(None);
    }
    match tipo {
        Some(tipo) => {
            let tipo = tipo.trim();
            if tipo.is_empty() {
                Err(StatusCode::BAD_REQUEST)
            } else {
                Ok(Some(tipo.to_owned()))
            }
        }
        None => Ok(None),
    }
}

fn map_activity_error(error: ActivityDbError) -> StatusCode {
    match error {
        ActivityDbError::ActivityTypeNotFound | ActivityDbError::PlanBNotFound => {
            StatusCode::UNPROCESSABLE_ENTITY
        }
        ActivityDbError::StudentNotFound
        | ActivityDbError::ClassNotFound
        | ActivityDbError::ActivityNotFound => StatusCode::NOT_FOUND,
        ActivityDbError::Database(_) | ActivityDbError::InvalidDateTime(_) => {
            StatusCode::INTERNAL_SERVER_ERROR
        }
    }
}

pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(get_activities))
        .routes(routes!(create_activity))
        .routes(routes!(get_activity))
        .routes(routes!(update_activity))
        .routes(routes!(set_activity_completion))
        .routes(routes!(delete_activity))
}
