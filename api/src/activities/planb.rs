//! Planes B gestionados por cada tutor.

use axum::{
    Json,
    extract::{Path, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use serde::{Deserialize, Serialize};
use utoipa::ToSchema;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{AppState, auth::backend::Backend, db::planb};

/// Datos de un plan B.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct PlanBRequest {
    /// Nombre del plan B.
    pub nombre: String,
    /// Descripción del plan B.
    pub descripcion: String,
    /// Pictogramas que componen el plan, en orden.
    #[serde(default)]
    pub pictogramas: Vec<u32>,
}

/// Plan B devuelto por la API.
#[derive(Debug, Clone, Serialize, ToSchema)]
pub struct PlanBResponse {
    pub id: i64,
    pub nombre: String,
    pub descripcion: String,
    pub pictogramas: Vec<u32>,
}

/// Listado de planes B del tutor autenticado
///
/// Devuelve únicamente los planes B cuyo tutor es el usuario autenticado.
#[utoipa::path(
    get,
    path = "/act/planb",
    responses(
        (status = 200, body = [PlanBResponse]),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es tutor")
    ),
    security(("bearerAuth" = [])),
    tag = "act"
)]
pub async fn list_plan_b(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
) -> Result<Json<Vec<PlanBResponse>>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_tutor(&state, &actor.id).await?;
    Ok(Json(
        planb::list(&state.pool, &actor.id)
            .await
            .map_err(map_plan_b_error)?,
    ))
}

/// Creación de un plan B
///
/// Crea un plan B asociado al tutor autenticado. Nadie puede crear planes en
/// nombre de otro tutor.
#[utoipa::path(
    post,
    path = "/act/planb",
    request_body = PlanBRequest,
    responses(
        (status = 201, body = PlanBResponse),
        (status = 400, description = "El nombre del plan está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es tutor")
    ),
    security(("bearerAuth" = [])),
    tag = "act"
)]
pub async fn create_plan_b(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Json(request): Json<PlanBRequest>,
) -> Result<(StatusCode, Json<PlanBResponse>), StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_tutor(&state, &actor.id).await?;
    let request = validate_request(request)?;
    let created = planb::create(&state.pool, &actor.id, &request)
        .await
        .map_err(map_plan_b_error)?;
    Ok((StatusCode::CREATED, Json(created)))
}

/// Detalle de un plan B
///
/// Cualquier usuario registrado puede consultar un plan B concreto por su
/// identificador, por ejemplo para mostrarlo desde una actividad.
#[utoipa::path(
    get,
    path = "/act/planb/{id}",
    params(("id" = i64, Path, description = "Identificador del plan B")),
    responses(
        (status = 200, body = PlanBResponse),
        (status = 401, description = "Falta autenticación"),
        (status = 404, description = "Plan B no encontrado")
    ),
    security(("bearerAuth" = [])),
    tag = "act"
)]
pub async fn get_plan_b(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
) -> Result<Json<PlanBResponse>, StatusCode> {
    auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    Ok(Json(
        planb::get_by_id(&state.pool, id)
            .await
            .map_err(map_plan_b_error)?,
    ))
}

/// Actualización de un plan B
///
/// Actualiza el plan B indicado solo si pertenece al tutor autenticado.
#[utoipa::path(
    post,
    path = "/act/planb/{id}",
    params(("id" = i64, Path, description = "Identificador del plan B")),
    request_body = PlanBRequest,
    responses(
        (status = 200, body = PlanBResponse),
        (status = 400, description = "El nombre del plan está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es tutor"),
        (status = 404, description = "Plan B no encontrado")
    ),
    security(("bearerAuth" = [])),
    tag = "act"
)]
pub async fn update_plan_b(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Json(request): Json<PlanBRequest>,
) -> Result<Json<PlanBResponse>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_tutor(&state, &actor.id).await?;
    let request = validate_request(request)?;
    Ok(Json(
        planb::update(&state.pool, &actor.id, id, &request)
            .await
            .map_err(map_plan_b_error)?,
    ))
}

/// Eliminación de un plan B
///
/// Elimina el plan B indicado solo si pertenece al tutor autenticado. Las
/// actividades que lo usaban dejan de tener plan B, pero se conservan.
#[utoipa::path(
    delete,
    path = "/act/planb/{id}",
    params(("id" = i64, Path, description = "Identificador del plan B")),
    responses(
        (status = 204),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es tutor"),
        (status = 404, description = "Plan B no encontrado")
    ),
    security(("bearerAuth" = [])),
    tag = "act"
)]
pub async fn delete_plan_b(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_tutor(&state, &actor.id).await?;
    planb::delete(&state.pool, &actor.id, id)
        .await
        .map_err(map_plan_b_error)?;
    Ok(StatusCode::NO_CONTENT)
}

async fn ensure_tutor(state: &AppState, user_id: &str) -> Result<(), StatusCode> {
    if is_tutor(state, user_id).await? {
        Ok(())
    } else {
        Err(StatusCode::FORBIDDEN)
    }
}

async fn is_tutor(state: &AppState, user_id: &str) -> Result<bool, StatusCode> {
    sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Tutor WHERE idTutor = ?)")
        .bind(user_id)
        .fetch_one(&state.pool)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)
}

fn validate_request(mut request: PlanBRequest) -> Result<PlanBRequest, StatusCode> {
    let nombre = request.nombre.trim();
    if nombre.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }
    request.nombre = nombre.to_owned();
    Ok(request)
}

fn map_plan_b_error(error: planb::PlanBDbError) -> StatusCode {
    match error {
        planb::PlanBDbError::NotFound => StatusCode::NOT_FOUND,
        planb::PlanBDbError::TutorNotFound => StatusCode::FORBIDDEN,
        planb::PlanBDbError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
    }
}

pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(list_plan_b, create_plan_b))
        .routes(routes!(get_plan_b, update_plan_b, delete_plan_b))
}
