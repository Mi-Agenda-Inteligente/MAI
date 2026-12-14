//! Actividades asignadas a una clase.

use axum::{
    Json,
    extract::{Path, Query, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    alum::activities::{ActivityDateQuery, ActivityRequest, ActivityResponse},
    auth::{UserRole, backend::Backend},
    db::{
        activity::{self, ActivityDbError},
        auth as auth_repository, classes as class_repository,
    },
};

/// Listado de actividades de una clase
///
/// Devuelve las actividades asociadas a la clase indicada. Pueden consultarlas
/// los administradores, los profesores que pertenecen a la clase y los alumnos
/// matriculados en ella.
///
/// Se puede filtrar opcionalmente por fecha de inicio y fecha de fin. Los
/// límites son inclusivos y cada filtro se aplica solo si se proporciona.
#[utoipa::path(
    get,
    path = "/class/{id}/act",
    params(
        ("id" = i64, Path, description = "Identificador de la clase"),
        ActivityDateQuery
    ),
    responses(
        (status = 200, body = [ActivityResponse]),
        (status = 401),
        (status = 403),
        (status = 404)
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn list_class_activities(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(class_id): Path<i64>,
    Query(filter): Query<ActivityDateQuery>,
) -> Result<Json<Vec<ActivityResponse>>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_class_access(&state, &actor.id, class_id, Access::Read).await?;
    Ok(Json(
        activity::list_for_class(&state.pool, class_id, filter.fecha_inicio, filter.fecha_fin)
            .await
            .map_err(map_activity_error)?,
    ))
}

/// Asignación de una actividad a una clase
///
/// Crea una actividad y la asocia a la clase indicada. Solo puede hacerlo un
/// profesor que pertenece a la clase o un administrador.
///
/// Solo los administradores pueden elegir el tipo de actividad. Las
/// actividades creadas por profesores son siempre de tipo `personal`.
#[utoipa::path(
    post,
    path = "/class/{id}/act",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    request_body = ActivityRequest,
    responses(
        (status = 201, body = ActivityResponse),
        (status = 401),
        (status = 403),
        (status = 404),
        (status = 422)
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn create_class_activity(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(class_id): Path<i64>,
    Json(request): Json<ActivityRequest>,
) -> Result<(StatusCode, Json<ActivityResponse>), StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_class_access(&state, &actor.id, class_id, Access::Manage).await?;
    let is_admin = has_role(&state, &actor.id, UserRole::Admin).await?;
    let mut request = request;
    request.tipo = resolve_create_type(request.tipo, is_admin)?;
    let created = activity::create_for_class(&state.pool, class_id, &request)
        .await
        .map_err(map_activity_error)?;
    Ok((StatusCode::CREATED, Json(created)))
}

/// Detalle de una actividad de una clase
///
/// Devuelve la actividad indicada si está asociada a la clase. Pueden
/// consultarla los administradores, los profesores de la clase y sus alumnos.
#[utoipa::path(
    get,
    path = "/class/{id}/act/{idAct}",
    params(
        ("id" = i64, Path, description = "Identificador de la clase"),
        ("idAct" = i64, Path, description = "Identificador de la actividad")
    ),
    responses(
        (status = 200, body = ActivityResponse),
        (status = 401),
        (status = 403),
        (status = 404)
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn get_class_activity(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path((class_id, activity_id)): Path<(i64, i64)>,
) -> Result<Json<ActivityResponse>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_class_access(&state, &actor.id, class_id, Access::Read).await?;
    Ok(Json(
        activity::get_for_class(&state.pool, class_id, activity_id)
            .await
            .map_err(map_activity_error)?,
    ))
}

/// Actualización de una actividad de una clase
///
/// Actualiza los datos de una actividad asociada a la clase. Solo puede
/// modificarla un profesor de la clase o un administrador.
///
/// Solo los administradores pueden cambiar el tipo de actividad; el resto de
/// usuarios mantiene el tipo que ya tuviera la actividad.
#[utoipa::path(
    post,
    path = "/class/{id}/act/{idAct}",
    params(
        ("id" = i64, Path, description = "Identificador de la clase"),
        ("idAct" = i64, Path, description = "Identificador de la actividad")
    ),
    request_body = ActivityRequest,
    responses(
        (status = 200, body = ActivityResponse),
        (status = 401),
        (status = 403),
        (status = 404),
        (status = 422)
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn update_class_activity(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path((class_id, activity_id)): Path<(i64, i64)>,
    Json(request): Json<ActivityRequest>,
) -> Result<Json<ActivityResponse>, StatusCode> {
    update_class_activity_impl(state, auth_session, class_id, activity_id, request).await
}

/// Eliminación de una actividad de una clase
///
/// Elimina la asociación de la actividad con la clase. Solo puede hacerlo un
/// profesor de la clase o un administrador.
#[utoipa::path(
    delete,
    path = "/class/{id}/act/{idAct}",
    params(
        ("id" = i64, Path, description = "Identificador de la clase"),
        ("idAct" = i64, Path, description = "Identificador de la actividad")
    ),
    responses(
        (status = 204),
        (status = 401),
        (status = 403),
        (status = 404)
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
pub async fn delete_class_activity(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path((class_id, activity_id)): Path<(i64, i64)>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_class_access(&state, &actor.id, class_id, Access::Manage).await?;
    activity::delete_for_class(&state.pool, class_id, activity_id)
        .await
        .map_err(map_activity_error)?;
    Ok(StatusCode::NO_CONTENT)
}

async fn update_class_activity_impl(
    state: AppState,
    auth_session: AuthSession<Backend>,
    class_id: i64,
    activity_id: i64,
    request: ActivityRequest,
) -> Result<Json<ActivityResponse>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_class_access(&state, &actor.id, class_id, Access::Manage).await?;
    let is_admin = has_role(&state, &actor.id, UserRole::Admin).await?;
    let mut request = request;
    request.tipo = resolve_update_type(request.tipo, is_admin)?;
    Ok(Json(
        activity::update_for_class(&state.pool, class_id, activity_id, &request)
            .await
            .map_err(map_activity_error)?,
    ))
}

#[derive(Clone, Copy)]
enum Access {
    Read,
    Manage,
}

/// Comprueba que el actor puede ver o gestionar las actividades de la clase.
async fn ensure_class_access(
    state: &AppState,
    actor_id: &str,
    class_id: i64,
    access: Access,
) -> Result<(), StatusCode> {
    class_repository::get_class(&state.pool, class_id)
        .await
        .map_err(map_class_error)?
        .ok_or(StatusCode::NOT_FOUND)?;

    if has_role(state, actor_id, UserRole::Admin).await? {
        return Ok(());
    }

    let is_professor = has_role(state, actor_id, UserRole::Profesor).await?;
    if is_professor
        && class_repository::professor_belongs_to_class(&state.pool, actor_id, class_id)
            .await
            .map_err(map_class_error)?
    {
        return Ok(());
    }

    if matches!(access, Access::Read) {
        let is_student = has_role(state, actor_id, UserRole::Alumno).await?;
        if is_student
            && class_repository::student_belongs_to_class(&state.pool, actor_id, class_id)
                .await
                .map_err(map_class_error)?
        {
            return Ok(());
        }
    }

    Err(StatusCode::FORBIDDEN)
}

async fn has_role(state: &AppState, user_id: &str, role: UserRole) -> Result<bool, StatusCode> {
    auth_repository::has_role(&state.pool, user_id, role)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)
}

fn map_class_error(_error: class_repository::ClassDbError) -> StatusCode {
    StatusCode::INTERNAL_SERVER_ERROR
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
        .routes(routes!(list_class_activities, create_class_activity))
        .routes(routes!(get_class_activity, delete_class_activity))
        .routes(routes!(update_class_activity))
}
