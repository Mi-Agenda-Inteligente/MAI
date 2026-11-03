use axum::{Json, extract::State, http::StatusCode};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    auth::backend::Backend,
    db::alum::{self, AlumDbError},
    users::dto::GetUsersResponse,
};

use super::dto::AssignStudentRequest;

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
                class: student.class,
            })
            .collect(),
    ))
}

#[utoipa::path(
    post,
    path = "/alum",
    request_body = AssignStudentRequest,
    responses(
        (status = 204),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no es tutor"),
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
    let tutor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_tutor(&state, &tutor.id).await?;
    alum::assign_student(&state.pool, &tutor.id, &request.student_id)
        .await
        .map_err(map_error)?;
    Ok(StatusCode::NO_CONTENT)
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

pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(get_alum))
        .routes(routes!(assign_alum))
}
