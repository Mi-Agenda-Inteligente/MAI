//! Manejadores HTTP de alumnos y asignaciones a tutores.

use axum::{
    Json,
    extract::{Path, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    auth::{
        UserRole,
        access::{has_role, require_admin, require_tutor},
        backend::Backend,
    },
    db::{alum, users},
    users::dto::GetUsersResponse,
};

use super::access::map_alum_error;
use super::dto::AssignStudentRequest;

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
    require_tutor(&state, &tutor.id).await?;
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
    let is_admin = has_role(&state, &actor.id, UserRole::Admin).await?;
    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }
    require_tutor(&state, &request.tutor_id).await?;
    alum::assign_student(&state.pool, &request.tutor_id, &request.student_id)
        .await
        .map_err(map_alum_error)?;
    Ok(StatusCode::NO_CONTENT)
}

/// Tutores de un alumno
///
/// Permite a un administrador consultar los tutores asignados a un alumno.
#[utoipa::path(
    get,
    path = "/alum/{id}/tutores",
    params(("id" = String, Path, description = "Identificador del alumno")),
    responses(
        (status = 200, body = [GetUsersResponse]),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no es administrador"),
        (status = 404, description = "El alumno no existe")
    ),
    security(("bearerAuth" = [])),
    tag = "alum"
)]
pub async fn get_tutores(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
) -> Result<Json<Vec<GetUsersResponse>>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &actor.id).await?;
    let student_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(&id)
            .fetch_one(&state.pool)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !student_exists {
        return Err(StatusCode::NOT_FOUND);
    }

    let all_users = users::get_users(&state.pool, None, None)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    let mut tutors = Vec::new();
    for user in all_users {
        if alum::is_tutor_of(&state.pool, &user.id, &id)
            .await
            .map_err(map_alum_error)?
        {
            tutors.push(GetUsersResponse {
                id: user.id,
                username: user.username,
                role: user.role,
                classes: user.classes,
            });
        }
    }
    Ok(Json(tutors))
}

/// Construye el router de alumnos y asignaciones a tutores.
pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(get_alum))
        .routes(routes!(assign_alum))
        .routes(routes!(get_tutores))
        .merge(super::activities::handlers::router())
}
