use axum::{
    Json,
    extract::{Path, Query, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    auth::{UserRole, access::has_role, backend::Backend},
    db::menu::students as repository,
};

use super::dto::{AssignStudentMenuRequest, StudentMenuQuery, StudentMenuResponse};

fn response(student_menu: repository::StudentMenuRecord) -> StudentMenuResponse {
    StudentMenuResponse {
        id_alum: student_menu.id_alum,
        id_menu: student_menu.id_menu,
        alias: student_menu.alias,
    }
}

fn map_db_error(error: repository::StudentMenuDbError) -> StatusCode {
    match error {
        repository::StudentMenuDbError::StudentNotFound => StatusCode::NOT_FOUND,
        repository::StudentMenuDbError::MenuTypeNotFound => StatusCode::UNPROCESSABLE_ENTITY,
        repository::StudentMenuDbError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
    }
}

/// Comprueba que el actor puede consultar y modificar menús de alumnos.
///
/// Pueden hacerlo los administradores y los alumnos que tengan asignada alguna
/// actividad del tipo `comedor`.
async fn ensure_menu_access(state: &AppState, actor_id: &str) -> Result<(), StatusCode> {
    if has_role(state, actor_id, UserRole::Admin).await? {
        return Ok(());
    }
    if repository::student_has_comedor_activity(&state.pool, actor_id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
    {
        return Ok(());
    }
    Err(StatusCode::FORBIDDEN)
}

#[utoipa::path(
    get,
    path = "/act/menu",
    summary = "Listado de menús de alumnos",
    description = "Devuelve todos los alumnos con su tipo de menú asignado, o null si no tienen ninguno, junto con su alias o nombre de usuario. Se puede filtrar opcionalmente por clase mediante clase. Solo pueden consultarlo los administradores y los alumnos que tengan asignada una actividad del tipo comedor.",
    params(StudentMenuQuery),
    responses(
        (status = 200, body = [StudentMenuResponse], description = "Listado de menús de alumnos"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador ni tiene asignada una actividad del tipo comedor")
    ),
    security(("bearerAuth" = [])),
    tag = "menu"
)]
/// Lista los menús de los alumnos.
///
/// Los alumnos sin menú asignado aparecen con `id_menu` a `null`. Si se indica
/// `clase`, solo se incluyen los alumnos pertenecientes a esa clase. Solo
/// pueden consultarlo los administradores y los alumnos que tengan asignada
/// alguna actividad del tipo `comedor`.
pub async fn list_student_menus(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Query(filter): Query<StudentMenuQuery>,
) -> Result<Json<Vec<StudentMenuResponse>>, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_menu_access(&state, &actor.id).await?;

    let student_menus = repository::list_student_menus(&state.pool, filter.clase)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .into_iter()
        .map(response)
        .collect();
    Ok(Json(student_menus))
}

#[utoipa::path(
    post,
    path = "/act/menu/{id_alum}",
    summary = "Asignar tipo de menú a un alumno",
    description = "Asigna o actualiza el tipo de menú de un alumno. Pueden hacerlo los administradores y los alumnos que tengan asignada una actividad del tipo comedor.",
    params(("id_alum" = String, Path, description = "Identificador del alumno")),
    request_body = AssignStudentMenuRequest,
    responses(
        (status = 204, description = "Tipo de menú asignado"),
        (status = 400, description = "El identificador del tipo de menú está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador ni tiene asignada una actividad del tipo comedor"),
        (status = 404, description = "No existe un alumno con ese identificador"),
        (status = 422, description = "No existe un tipo de menú con ese identificador")
    ),
    security(("bearerAuth" = [])),
    tag = "menu"
)]
/// Asigna o actualiza el tipo de menú de un alumno.
///
/// Pueden hacerlo los administradores y los alumnos que tengan asignada alguna
/// actividad del tipo `comedor`. Si el alumno ya tenía un tipo de menú
/// asignado, se sustituye por el nuevo.
pub async fn assign_student_menu(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id_alum): Path<String>,
    Json(request): Json<AssignStudentMenuRequest>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    ensure_menu_access(&state, &actor.id).await?;

    let menu_id = request.id_menu.trim();
    if menu_id.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    repository::assign_student_menu(&state.pool, &id_alum, menu_id)
        .await
        .map_err(map_db_error)?;
    Ok(StatusCode::NO_CONTENT)
}

pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new().routes(routes!(list_student_menus, assign_student_menu))
}
