use axum::extract::Path;
use axum::{Json, extract::State, http::StatusCode};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    auth::backend::Backend,
    db::activity::{self, ActivityDbError},
    db::alum::{self, AlumDbError},
    users::dto::GetUsersResponse,
};

use super::activity::{ActivityRequest, ActivityResponse};
use super::dto::AssignStudentRequest;

#[utoipa::path(
    get,
    path = "/alum",
    summary = "Lista los alumnos asignados al tutor autenticado",
    description = "Devuelve los alumnos relacionados con el tutor autenticado mediante Tutoria. El usuario debe tener un rol de tutor.",
    responses(
        (status = 200, body = [GetUsersResponse]),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no es tutor")
    ),
    security(("bearerAuth" = [])),
    tag = "alum"
)]
pub async fn get_alum(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
) -> Result<Json<Vec<GetUsersResponse>>, StatusCode> {
    let tutor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_tutor(&state, &tutor.id).await?;
    let students = alum::get_students(&state.pool, &tutor.id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    Ok(Json(
        students
            .into_iter()
            .map(|student| GetUsersResponse {
                id: student.id,
                username: student.username,
                role: student.role,
                class: student.class,
            })
            .collect(),
    ))
}

#[utoipa::path(
    post,
    path = "/alum",
    summary = "Asigna un alumno a un tutor",
    description = "Permite a un administrador crear una relación de tutoría entre el alumno indicado por student_id y el tutor indicado por tutor_id.",
    request_body = AssignStudentRequest,
    responses(
        (status = 204),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no puede asignar alumnos a ese tutor"),
        (status = 404, description = "El tutor o el alumno no existe")
    ),
    security(("bearerAuth" = [])),
    tag = "alum"
)]
pub async fn assign_alum(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Json(request): Json<AssignStudentRequest>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = crate::db::auth::has_role(&state.pool, &actor.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }
    ensure_tutor(&state, &request.tutor_id).await?;
    alum::assign_student(&state.pool, &request.tutor_id, &request.student_id)
        .await
        .map_err(map_error)?;
    Ok(StatusCode::NO_CONTENT)
}

#[utoipa::path(
    get,
    path = "/alum/{id}/act",
    summary = "Lista las actividades de un alumno",
    description = "Devuelve todas las actividades asociadas al alumno indicado. Solo puede acceder el propio alumno o uno de sus tutores.",
    params(("id" = String, Path, description = "Identificador del alumno")),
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
) -> Result<Json<Vec<ActivityResponse>>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_can_access_student(&state, &actor.id, &id).await?;
    Ok(Json(
        activity::list(&state.pool, &id)
            .await
            .map_err(map_activity_error)?,
    ))
}

#[utoipa::path(
    post,
    path = "/alum/{id}/act",
    summary = "Crea una actividad para un alumno",
    description = "Crea y asocia una nueva actividad al alumno indicado. Solo puede hacerlo el propio alumno o uno de sus tutores.",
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
    let created = activity::create(&state.pool, &id, &request)
        .await
        .map_err(map_activity_error)?;
    Ok((StatusCode::CREATED, Json(created)))
}

#[utoipa::path(
    get,
    path = "/alum/{id}/act/{idAct}",
    summary = "Obtiene el detalle de una actividad",
    description = "Devuelve los datos de la actividad indicada si pertenece al alumno. Solo puede acceder el propio alumno o uno de sus tutores.",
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

#[utoipa::path(
    post,
    path = "/alum/{id}/act/{idAct}",
    summary = "Modifica una actividad",
    description = "Actualiza los datos de una actividad del alumno indicado. Solo puede modificarla el propio alumno o uno de sus tutores.",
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
    Ok(Json(
        activity::update(&state.pool, &id, id_act, &request)
            .await
            .map_err(map_activity_error)?,
    ))
}

async fn ensure_tutor(state: &AppState, id: &str) -> Result<(), StatusCode> {
    let is_tutor: bool = sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Tutor WHERE idTutor = ?)")
        .bind(id)
        .fetch_one(&state.pool)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if is_tutor {
        Ok(())
    } else {
        Err(StatusCode::FORBIDDEN)
    }
}

fn map_error(error: AlumDbError) -> StatusCode {
    match error {
        AlumDbError::TutorNotFound | AlumDbError::StudentNotFound => StatusCode::NOT_FOUND,
        AlumDbError::Database(_) | AlumDbError::UnknownRole { .. } => {
            StatusCode::INTERNAL_SERVER_ERROR
        }
    }
}

async fn ensure_can_access_student(
    state: &AppState,
    actor_id: &str,
    student_id: &str,
) -> Result<(), StatusCode> {
    let is_student: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(actor_id)
            .fetch_one(&state.pool)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if actor_id == student_id && is_student {
        return Ok(());
    }
    if alum::is_tutor_of(&state.pool, actor_id, student_id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
    {
        return Ok(());
    }
    let student_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(student_id)
            .fetch_one(&state.pool)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !student_exists {
        return Err(StatusCode::NOT_FOUND);
    }
    Err(StatusCode::FORBIDDEN)
}

fn map_activity_error(error: ActivityDbError) -> StatusCode {
    match error {
        ActivityDbError::StudentNotFound | ActivityDbError::ActivityNotFound => {
            StatusCode::NOT_FOUND
        }
        ActivityDbError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
    }
}

pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(get_alum))
        .routes(routes!(assign_alum))
        .routes(routes!(get_activities))
        .routes(routes!(create_activity))
        .routes(routes!(get_activity))
        .routes(routes!(update_activity))
}
