use axum::{
    Json,
    extract::{Query, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    activities::{AdminActivityQuery, AdminActivityRequest, AdminActivityResponse},
    auth::{UserRole, backend::Backend},
    db::{
        activity::{self, ActivityDbError},
        auth as auth_repository,
    },
};

/// Listado de actividades
///
/// Devuelve todas las actividades, estén o no asignadas a alumnos o clases.
/// Solo los administradores pueden consultarlas y se pueden filtrar por tipo.
#[utoipa::path(
    get,
    path = "/act",
    params(AdminActivityQuery),
    responses(
        (status = 200, body = [AdminActivityResponse]),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador")
    ),
    security(("bearerAuth" = [])),
    tag = "act"
)]
pub async fn list_admin_activities(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Query(filter): Query<AdminActivityQuery>,
) -> Result<Json<Vec<AdminActivityResponse>>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;

    Ok(Json(
        activity::list_all(&state.pool, filter.tipo.as_deref())
            .await
            .map_err(map_activity_error)?,
    ))
}

/// Creación de una actividad sin asignar
///
/// Crea una actividad con el tipo indicado sin asociarla a ningún alumno ni a
/// ninguna clase. Solo los administradores pueden hacerlo.
#[utoipa::path(
    post,
    path = "/act",
    request_body = AdminActivityRequest,
    responses(
        (status = 201, body = AdminActivityResponse),
        (status = 400, description = "El tipo de actividad está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 422, description = "El tipo de actividad no existe")
    ),
    security(("bearerAuth" = [])),
    tag = "act"
)]
pub async fn create_admin_activity(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Json(mut request): Json<AdminActivityRequest>,
) -> Result<(StatusCode, Json<AdminActivityResponse>), StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    request.tipo = request.tipo.trim().to_owned();
    if request.tipo.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    let created = activity::create_unassigned(&state.pool, &request)
        .await
        .map_err(map_activity_error)?;
    Ok((StatusCode::CREATED, Json(created)))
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
    OpenApiRouter::new().routes(routes!(list_admin_activities, create_admin_activity))
}
