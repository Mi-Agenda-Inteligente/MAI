use axum::{
    Json,
    extract::{Path, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    auth::{UserRole, backend::Backend},
    db::{auth as auth_repository, menu::types as repository},
};

use super::dto::{MenuTypeRequest, MenuTypeResponse};

fn response(menu_type: repository::MenuTypeRecord) -> MenuTypeResponse {
    MenuTypeResponse { id: menu_type.id }
}

fn map_db_error(error: repository::MenuTypeDbError) -> StatusCode {
    match error {
        repository::MenuTypeDbError::NotFound => StatusCode::NOT_FOUND,
        repository::MenuTypeDbError::AlreadyExists => StatusCode::CONFLICT,
        repository::MenuTypeDbError::InUse => StatusCode::CONFLICT,
        repository::MenuTypeDbError::Database(sqlx::Error::Database(error))
            if error.is_unique_violation() =>
        {
            StatusCode::CONFLICT
        }
        repository::MenuTypeDbError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
    }
}

#[utoipa::path(
    get,
    path = "/act/menu/types",
    summary = "Listar tipos de menú",
    description = "Devuelve todos los tipos de menú ordenados por identificador. Cualquier usuario puede consultarlos.",
    responses(
        (status = 200, body = [MenuTypeResponse], description = "Listado de tipos de menú")
    ),
    tag = "menu-types"
)]
/// Lista todos los tipos de menú.
///
/// Cualquier usuario, autenticado o no, puede consultar los tipos de menú.
pub async fn list_menu_types(
    State(state): State<AppState>,
) -> Result<Json<Vec<MenuTypeResponse>>, StatusCode> {
    let menu_types = repository::list_menu_types(&state.pool)
        .await
        .map_err(map_db_error)?
        .into_iter()
        .map(response)
        .collect();
    Ok(Json(menu_types))
}

#[utoipa::path(
    post,
    path = "/act/menu/types",
    summary = "Crear tipo de menú",
    description = "Crea un tipo de menú con el identificador indicado. Solo los administradores pueden crear tipos; el identificador debe ser no vacío y único.",
    request_body = MenuTypeRequest,
    responses(
        (status = 201, body = MenuTypeResponse, description = "Tipo de menú creado"),
        (status = 400, description = "El identificador está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 409, description = "Ya existe un tipo de menú con ese identificador")
    ),
    security(("bearerAuth" = [])),
    tag = "menu-types"
)]
/// Crea un tipo de menú.
///
/// Solo los administradores pueden crear tipos de menú. El identificador se
/// recorta antes de guardarlo y debe ser no vacío y único.
pub async fn create_menu_type(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Json(request): Json<MenuTypeRequest>,
) -> Result<(StatusCode, Json<MenuTypeResponse>), StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    let id = request.id.trim();
    if id.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    repository::create_menu_type(&state.pool, id)
        .await
        .map_err(map_db_error)?;
    Ok((
        StatusCode::CREATED,
        Json(MenuTypeResponse { id: id.to_owned() }),
    ))
}

#[utoipa::path(
    post,
    path = "/act/menu/types/{id}",
    summary = "Actualizar tipo de menú",
    description = "Cambia el identificador de un tipo de menú. Solo los administradores pueden hacerlo; el identificador nuevo debe ser no vacío y único. Los alumnos que tenían asignado el tipo anterior pasan a tener el nuevo.",
    params(("id" = String, Path, description = "Identificador actual del tipo de menú")),
    request_body = MenuTypeRequest,
    responses(
        (status = 204, description = "Tipo de menú actualizado"),
        (status = 400, description = "El identificador está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe un tipo de menú con ese identificador"),
        (status = 409, description = "Ya existe un tipo de menú con el identificador nuevo")
    ),
    security(("bearerAuth" = [])),
    tag = "menu-types"
)]
/// Cambia el identificador de un tipo de menú.
///
/// Solo los administradores pueden actualizar tipos de menú. Las asignaciones
/// de menú de los alumnos se actualizan en la misma transacción.
pub async fn update_menu_type(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
    Json(request): Json<MenuTypeRequest>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    let new_id = request.id.trim();
    if new_id.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    repository::rename_menu_type(&state.pool, &id, new_id)
        .await
        .map_err(map_db_error)?;
    Ok(StatusCode::NO_CONTENT)
}

#[utoipa::path(
    delete,
    path = "/act/menu/types/{id}",
    summary = "Eliminar tipo de menú",
    description = "Elimina un tipo de menú que no esté asignado a ningún alumno. Solo los administradores pueden hacerlo.",
    params(("id" = String, Path, description = "Identificador del tipo de menú")),
    responses(
        (status = 204, description = "Tipo de menú eliminado"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe un tipo de menú con ese identificador"),
        (status = 409, description = "El tipo de menú está asignado a algún alumno")
    ),
    security(("bearerAuth" = [])),
    tag = "menu-types"
)]
/// Elimina un tipo de menú por su identificador.
///
/// Solo los administradores pueden eliminar tipos de menú y no se puede
/// eliminar uno que esté asignado a algún alumno.
pub async fn delete_menu_type(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;

    repository::delete_menu_type(&state.pool, &id)
        .await
        .map_err(map_db_error)?;
    Ok(StatusCode::NO_CONTENT)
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
    OpenApiRouter::new()
        .routes(routes!(list_menu_types, create_menu_type))
        .routes(routes!(update_menu_type))
        .routes(routes!(delete_menu_type))
}
