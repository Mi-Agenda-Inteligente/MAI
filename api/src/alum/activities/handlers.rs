//! Manejadores HTTP de actividades de los alumnos.

use axum::extract::{Path, Query};
use axum::{Json, extract::State, http::StatusCode};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    alum::access::{ensure_can_access_student, map_alum_error},
    auth::{
        UserRole,
        access::{has_role, require_tutor},
        backend::Backend,
    },
    db::{activity, alum, planb},
};

use super::{
    dto::{ActivityCompletionRequest, ActivityDateQuery, ActivityRequest, ActivityResponse},
    support::{map_activity_error, resolve_create_type, resolve_update_type},
};

/// Listado de actividades de un alumno
///
/// Devuelve todas las actividades asociadas al alumno indicado. Puede acceder
/// el propio alumno, uno de sus tutores o un administrador.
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
/// actividades para sus alumnos tutorizados y un administrador para cualquier
/// alumno. El propio alumno solo puede crearlas si tiene activada la opción de
/// independencia.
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
    ensure_independence(&state, &actor.id, &id).await?;
    ensure_can_assign_plan(&state, &actor.id, request.planb_id, None).await?;
    let is_admin = has_role(&state, &actor.id, UserRole::Admin).await?;
    let mut request = request;
    request.tipo = resolve_create_type(request.tipo, is_admin)?;
    let created = activity::create(&state.pool, &id, &request)
        .await
        .map_err(map_activity_error)?;
    Ok((StatusCode::CREATED, Json(created)))
}

/// Detalle de una actividad de un alumno
///
/// Devuelve los datos de la actividad indicada si pertenece al alumno. Puede
/// acceder el propio alumno, uno de sus tutores o un administrador.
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
/// Actualiza los datos de una actividad del alumno indicado. Puede modificarla
/// el propio alumno, uno de sus tutores o un administrador.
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
    ensure_independence(&state, &actor.id, &id).await?;
    let is_admin = has_role(&state, &actor.id, UserRole::Admin).await?;
    let mut request = request;
    request.tipo = resolve_update_type(request.tipo, is_admin)?;

    // Solo los tutores cambian el plan B. Quien no lo es (alumno o
    // administrador) conserva el que ya tuviera la actividad, aunque envíe
    // otro valor: se ignora, para no borrarlo sin querer al editar.
    let current_plan = activity::get(&state.pool, &id, id_act)
        .await
        .map_err(map_activity_error)?
        .planb_id;
    if require_tutor(&state, &actor.id).await.is_ok() {
        ensure_can_assign_plan(&state, &actor.id, request.planb_id, current_plan).await?;
    } else {
        request.planb_id = current_plan;
    }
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
/// de sus alumnos tutorizados y un administrador las de cualquier alumno. El
/// propio alumno solo puede eliminarlas si tiene activada la opción de
/// independencia.
///
/// Si la actividad estaba asignada a una clase, también se desasigna de ella.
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
    ensure_independence(&state, &actor.id, &id).await?;
    activity::delete(&state.pool, &id, id_act)
        .await
        .map_err(map_activity_error)?;
    Ok(StatusCode::NO_CONTENT)
}

/// Comprueba que el actor puede asignar el plan B indicado a una actividad.
///
/// Solo los tutores pueden asignar planes B y solo uno de los suyos. Si el plan
/// es el que la actividad ya tenía (`current`), no se vuelve a comprobar: así
/// un tutor puede editar una actividad cuyo plan puso otro tutor.
async fn ensure_can_assign_plan(
    state: &AppState,
    actor_id: &str,
    planb_id: Option<i64>,
    current: Option<i64>,
) -> Result<(), StatusCode> {
    let Some(plan_id) = planb_id else {
        return Ok(());
    };
    if Some(plan_id) == current {
        return Ok(());
    }
    require_tutor(state, actor_id).await?;
    planb::get(&state.pool, actor_id, plan_id)
        .await
        .map(|_| ())
        .map_err(|error| match error {
            planb::PlanBDbError::NotFound => StatusCode::UNPROCESSABLE_ENTITY,
            planb::PlanBDbError::TutorNotFound => StatusCode::FORBIDDEN,
            planb::PlanBDbError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
        })
}

/// Un alumno solo puede gestionar sus propias actividades si tiene activada la
/// opción de independencia. Los tutores no están sujetos a esta restricción.
async fn ensure_independence(
    state: &AppState,
    actor_id: &str,
    student_id: &str,
) -> Result<(), StatusCode> {
    if actor_id != student_id {
        return Ok(());
    }
    if alum::has_independence(&state.pool, student_id)
        .await
        .map_err(map_alum_error)?
    {
        Ok(())
    } else {
        Err(StatusCode::FORBIDDEN)
    }
}

/// Construye el router de actividades de los alumnos.
pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(get_activities))
        .routes(routes!(create_activity))
        .routes(routes!(get_activity))
        .routes(routes!(update_activity))
        .routes(routes!(set_activity_completion))
        .routes(routes!(delete_activity))
}
