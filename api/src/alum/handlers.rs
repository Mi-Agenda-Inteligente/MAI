use axum::{
    Json,
    extract::{Path, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{AppState, auth::backend::Backend, db::alum, users::dto::GetUsersResponse};

use super::access::map_alum_error;
use super::dto::{AssignSchoolTaskRequest, AssignStudentRequest};

/// Listado de alumnos tutorizados
///
/// Devuelve los alumnos relacionados con el tutor autenticado mediante
/// `Tutoria`. El usuario debe tener un rol de tutor.
#[utoipa::path(
    get,
    path = "/alum",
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
                classes: student.classes,
            })
            .collect(),
    ))
}

/// Asignación de alumnos a tutores
///
/// Permite a un administrador crear una relación de tutoría entre el alumno
/// indicado por `student_id` y el tutor indicado por `tutor_id`.
#[utoipa::path(
    post,
    path = "/alum",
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
        .map_err(map_alum_error)?;
    Ok(StatusCode::NO_CONTENT)
}

/// Asignación de una tarea escolar a un alumno
///
/// Solo un administrador puede solicitar la asignación. La persistencia de
/// tareas escolares todavía no está implementada, por lo que las solicitudes
/// válidas responden con HTTP 501.
#[utoipa::path(
    post,
    path = "/alum/{id}/tarea-escolar",
    params(("id" = String, Path, description = "Identificador del alumno")),
    request_body = AssignSchoolTaskRequest,
    responses(
        (status = 501, description = "La asignación de tareas escolares todavía no está implementada"),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no es administrador"),
        (status = 404, description = "Alumno no encontrado"),
        (status = 422, description = "La tarea escolar no es válida")
    ),
    security(("bearerAuth" = [])),
    tag = "alum"
)]
pub async fn assign_school_task(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
    Json(_request): Json<AssignSchoolTaskRequest>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = crate::db::auth::has_role(&state.pool, &actor.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }

    let is_student: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(&id)
            .fetch_one(&state.pool)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !is_student {
        return Err(StatusCode::NOT_FOUND);
    }

    Err(StatusCode::NOT_IMPLEMENTED)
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

pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(get_alum))
        .routes(routes!(assign_alum))
        .routes(routes!(assign_school_task))
        .merge(super::activities::handlers::router())
}
