//! Manejadores HTTP de menús entregados.

use axum::{
    Json,
    extract::{Path, Query, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{AppState, auth::backend::Backend, db::menu::delivered as repository};

use super::super::access::ensure_menu_access;
use super::dto::{DeliveredMenuQuery, SetDeliveredMenuRequest, StudentDeliveredMenuResponse};

fn response(delivered_menu: repository::DeliveredMenuRecord) -> StudentDeliveredMenuResponse {
    StudentDeliveredMenuResponse {
        id_alum: delivered_menu.id_alum,
        entregado: delivered_menu.entregado,
        alias: delivered_menu.alias,
    }
}

fn map_db_error(error: repository::DeliveredMenuDbError) -> StatusCode {
    match error {
        repository::DeliveredMenuDbError::StudentNotFound => StatusCode::NOT_FOUND,
        repository::DeliveredMenuDbError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
    }
}

#[utoipa::path(
    get,
    path = "/act/menu",
    summary = "Listado de menús entregados",
    description = "Devuelve todos los alumnos con el estado de entrega de su menú, o null si no hay registro, junto con su alias o nombre de usuario. Se puede filtrar opcionalmente por clase mediante clase. Solo pueden consultarlo los administradores y los alumnos que tengan asignada una actividad del tipo menu.",
    params(DeliveredMenuQuery),
    responses(
        (status = 200, body = [StudentDeliveredMenuResponse], description = "Listado de menús entregados"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador ni tiene asignada una actividad del tipo menu")
    ),
    security(("bearerAuth" = [])),
    tag = "menu"
)]
/// Lista el estado de entrega del menú de los alumnos.
///
/// Los alumnos sin registro de entrega aparecen con `entregado` a `null`. Si se
/// indica `clase`, solo se incluyen los alumnos pertenecientes a esa clase.
/// Solo pueden consultarlo los administradores y los alumnos que tengan
/// asignada alguna actividad del tipo `menu`.
pub async fn list_delivered_menus(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Query(filter): Query<DeliveredMenuQuery>,
) -> Result<Json<Vec<StudentDeliveredMenuResponse>>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_menu_access(&state, &actor.id).await?;

    let delivered_menus = repository::list_delivered_menus(&state.pool, filter.clase)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .into_iter()
        .map(response)
        .collect();
    Ok(Json(delivered_menus))
}

#[utoipa::path(
    post,
    path = "/act/menu/{id_alum}",
    summary = "Registrar entrega de menú a un alumno",
    description = "Crea o actualiza el estado de entrega del menú de un alumno. Pueden hacerlo los administradores y los alumnos que tengan asignada una actividad del tipo menu.",
    params(("id_alum" = String, Path, description = "Identificador del alumno")),
    request_body = SetDeliveredMenuRequest,
    responses(
        (status = 204, description = "Estado de entrega guardado"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador ni tiene asignada una actividad del tipo menu"),
        (status = 404, description = "No existe un alumno con ese identificador"),
        (status = 422, description = "El cuerpo no indica si el menú está entregado")
    ),
    security(("bearerAuth" = [])),
    tag = "menu"
)]
/// Registra o actualiza la entrega del menú de un alumno.
///
/// Pueden hacerlo los administradores y los alumnos que tengan asignada alguna
/// actividad del tipo `menu`.
pub async fn set_delivered_menu(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id_alum): Path<String>,
    Json(request): Json<SetDeliveredMenuRequest>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_menu_access(&state, &actor.id).await?;

    repository::set_delivered_menu(&state.pool, &id_alum, request.entregado)
        .await
        .map_err(map_db_error)?;
    Ok(StatusCode::NO_CONTENT)
}

/// Construye el router de menús entregados.
pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new().routes(routes!(list_delivered_menus, set_delivered_menu))
}
