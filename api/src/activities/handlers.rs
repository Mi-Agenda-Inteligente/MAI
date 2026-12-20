//! Manejadores HTTP de actividades sin asignar.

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
    alum::activities::support::map_activity_error,
    auth::{access::require_admin, backend::Backend},
    db::activity,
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

/// Construye el router de actividades sin asignar.
pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new().routes(routes!(list_admin_activities, create_admin_activity))
}
