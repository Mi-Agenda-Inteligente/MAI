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
    db::{auth as auth_repository, classes as repository},
};

use super::dto::{ClassMemberResponse, ClassRequest, ClassResponse};

fn response(class: repository::ClassRecord) -> ClassResponse {
    ClassResponse {
        id: class.id,
        nombre: class.nombre,
    }
}

fn map_db_error(error: repository::ClassDbError) -> StatusCode {
    match error {
        repository::ClassDbError::NotFound => StatusCode::NOT_FOUND,
        repository::ClassDbError::MemberNotFound => StatusCode::NOT_FOUND,
        repository::ClassDbError::WrongMemberRole => StatusCode::UNPROCESSABLE_ENTITY,
        repository::ClassDbError::UnsupportedRole => StatusCode::UNPROCESSABLE_ENTITY,
        repository::ClassDbError::Database(sqlx::Error::Database(error))
            if error.is_unique_violation() =>
        {
            StatusCode::CONFLICT
        }
        repository::ClassDbError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
    }
}

#[utoipa::path(
    get,
    path = "/class",
    summary = "Listar clases",
    description = "Los administradores obtienen todas las clases. Los profesores solo obtienen las clases a las que pertenecen.",
    responses(
        (status = 200, body = [ClassResponse], description = "Listado de clases permitidas para el solicitante"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador ni profesor")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Lista las clases visibles para el usuario autenticado.
///
/// Los administradores reciben todas las clases; los profesores, únicamente
/// aquellas a las que están asociados. Otros roles reciben `403 Forbidden`.
pub async fn list_classes(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
) -> Result<Json<Vec<ClassResponse>>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    let professor_id = if is_admin {
        None
    } else if auth_repository::has_role(&state.pool, &user.id, UserRole::Profesor)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
    {
        Some(user.id.as_str())
    } else {
        return Err(StatusCode::FORBIDDEN);
    };

    let classes = repository::list_classes(&state.pool, professor_id)
        .await
        .map_err(map_db_error)?
        .into_iter()
        .map(response)
        .collect();
    Ok(Json(classes))
}

#[utoipa::path(
    post,
    path = "/class",
    summary = "Crear clase",
    description = "Crea una clase con el nombre indicado. Solo los administradores pueden crear clases; el nombre debe ser no vacío y único.",
    request_body = ClassRequest,
    responses(
        (status = 201, body = ClassResponse, description = "Clase creada"),
        (status = 400, description = "El nombre está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 409, description = "Ya existe una clase con ese nombre")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Crea una clase con el nombre recibido en la solicitud.
///
/// Solo los administradores pueden crear clases. El nombre se recorta antes
/// de guardarlo y debe ser no vacío y único.
pub async fn create_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Json(request): Json<ClassRequest>,
) -> Result<(StatusCode, Json<ClassResponse>), StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    let nombre = request.nombre.trim();
    if nombre.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    let id = repository::create_class(&state.pool, nombre)
        .await
        .map_err(map_db_error)?;
    Ok((
        StatusCode::CREATED,
        Json(ClassResponse {
            id,
            nombre: nombre.to_owned(),
        }),
    ))
}

#[utoipa::path(
    get,
    path = "/class/{id}",
    summary = "Consultar clase",
    description = "Devuelve una clase por su identificador. Los profesores solo pueden consultar clases a las que pertenecen; los administradores pueden consultar cualquiera.",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    responses(
        (status = 200, body = ClassResponse, description = "Clase consultada"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no puede consultar esta clase"),
        (status = 404, description = "No existe una clase con ese identificador")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Consulta una clase por su identificador.
///
/// Los administradores pueden consultar cualquier clase y los profesores
/// únicamente las clases a las que pertenecen. Devuelve `404 Not Found` si la
/// clase no existe.
pub async fn get_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
) -> Result<Json<ClassResponse>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !is_admin {
        let is_professor = auth_repository::has_role(&state.pool, &user.id, UserRole::Profesor)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
        if !is_professor {
            return Err(StatusCode::FORBIDDEN);
        }
    }

    let class = repository::get_class(&state.pool, id)
        .await
        .map_err(map_db_error)?
        .ok_or(StatusCode::NOT_FOUND)?;
    if !is_admin
        && !repository::professor_belongs_to_class(&state.pool, &user.id, id)
            .await
            .map_err(map_db_error)?
    {
        return Err(StatusCode::FORBIDDEN);
    }
    Ok(Json(response(class)))
}

#[utoipa::path(
    get,
    path = "/class/{id}/prof",
    summary = "Consultar profesores asignados",
    description = "Devuelve los profesores asignados a una clase. Pueden consultarlos los administradores y los profesores que pertenecen a la clase.",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    responses(
        (status = 200, body = [ClassMemberResponse], description = "Profesores asignados"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no puede consultar los miembros de esta clase"),
        (status = 404, description = "No existe una clase con ese identificador")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Consulta los profesores asignados a una clase.
///
/// Los administradores pueden consultar cualquier clase; los profesores solo
/// las clases a las que pertenecen.
pub async fn get_class_professors(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
) -> Result<Json<Vec<ClassMemberResponse>>, StatusCode> {
    get_class_members(&state, auth_session, id, UserRole::Profesor).await
}

#[utoipa::path(
    post,
    path = "/class/{id}/prof",
    summary = "Asignar profesores a una clase",
    description = "Asigna en lote los profesores indicados. Solo los administradores pueden modificar asignaciones; enviar IDs repetidos es seguro e idempotente.",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    request_body = Vec<String>,
    responses(
        (status = 204, description = "Profesores asignados"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe la clase o alguno de los usuarios"),
        (status = 422, description = "Alguno de los usuarios no es profesor")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Asigna en lote profesores a una clase.
///
/// El cuerpo es una lista JSON de identificadores de usuario. Solo los
/// administradores pueden modificar asignaciones y la operación valida toda
/// la lista antes de guardar cambios.
pub async fn add_class_professors(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Json(member_ids): Json<Vec<String>>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    repository::add_members_to_class(&state.pool, id, UserRole::Profesor, &member_ids)
        .await
        .map_err(map_db_error)?;
    Ok(StatusCode::NO_CONTENT)
}

#[utoipa::path(
    delete,
    path = "/class/{id}/prof",
    summary = "Quitar profesores de una clase",
    description = "Quita en lote de la clase a los profesores indicados. Solo los administradores pueden modificar asignaciones.",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    request_body = Vec<String>,
    responses(
        (status = 204, description = "Profesores quitados"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe la clase o alguno de los usuarios"),
        (status = 422, description = "Alguno de los usuarios no es profesor")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Quita en lote profesores de una clase.
///
/// El cuerpo es una lista JSON de identificadores de usuario. Solo los
/// administradores pueden modificar asignaciones; la operación valida toda
/// la lista antes de guardar cambios.
pub async fn remove_class_professors(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Json(member_ids): Json<Vec<String>>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    repository::remove_members_from_class(&state.pool, id, UserRole::Profesor, &member_ids)
        .await
        .map_err(map_db_error)?;
    Ok(StatusCode::NO_CONTENT)
}

#[utoipa::path(
    get,
    path = "/class/{id}/alum",
    summary = "Consultar alumnos asignados",
    description = "Devuelve los alumnos asignados a una clase. Pueden consultarlos los administradores y los profesores que pertenecen a la clase.",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    responses(
        (status = 200, body = [ClassMemberResponse], description = "Alumnos asignados"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no puede consultar los miembros de esta clase"),
        (status = 404, description = "No existe una clase con ese identificador")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Consulta los alumnos asignados a una clase.
///
/// Los administradores pueden consultar cualquier clase; los profesores solo
/// las clases a las que pertenecen.
pub async fn get_class_students(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
) -> Result<Json<Vec<ClassMemberResponse>>, StatusCode> {
    get_class_members(&state, auth_session, id, UserRole::Alumno).await
}

#[utoipa::path(
    post,
    path = "/class/{id}/alum",
    summary = "Asignar alumnos a una clase",
    description = "Asigna en lote los alumnos indicados. Solo los administradores pueden modificar asignaciones; enviar IDs repetidos es seguro e idempotente.",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    request_body = Vec<String>,
    responses(
        (status = 204, description = "Alumnos asignados"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe la clase o alguno de los usuarios"),
        (status = 422, description = "Alguno de los usuarios no es alumno")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Asigna en lote alumnos a una clase.
///
/// El cuerpo es una lista JSON de identificadores de usuario. Solo los
/// administradores pueden modificar asignaciones y la operación valida toda
/// la lista antes de guardar cambios.
pub async fn add_class_students(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Json(member_ids): Json<Vec<String>>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    repository::add_members_to_class(&state.pool, id, UserRole::Alumno, &member_ids)
        .await
        .map_err(map_db_error)?;
    Ok(StatusCode::NO_CONTENT)
}

#[utoipa::path(
    delete,
    path = "/class/{id}/alum",
    summary = "Quitar alumnos de una clase",
    description = "Quita en lote de la clase a los alumnos indicados. Solo los administradores pueden modificar asignaciones.",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    request_body = Vec<String>,
    responses(
        (status = 204, description = "Alumnos quitados"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe la clase o alguno de los usuarios"),
        (status = 422, description = "Alguno de los usuarios no es alumno")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Quita en lote alumnos de una clase.
///
/// El cuerpo es una lista JSON de identificadores de usuario. Solo los
/// administradores pueden modificar asignaciones; la operación valida toda
/// la lista antes de guardar cambios.
pub async fn remove_class_students(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Json(member_ids): Json<Vec<String>>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    repository::remove_members_from_class(&state.pool, id, UserRole::Alumno, &member_ids)
        .await
        .map_err(map_db_error)?;
    Ok(StatusCode::NO_CONTENT)
}

async fn get_class_members(
    state: &AppState,
    auth_session: AuthSession<Backend>,
    class_id: i64,
    member_role: UserRole,
) -> Result<Json<Vec<ClassMemberResponse>>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    let is_professor = if is_admin {
        false
    } else {
        let is_professor = auth_repository::has_role(&state.pool, &user.id, UserRole::Profesor)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
        if !is_professor {
            return Err(StatusCode::FORBIDDEN);
        }
        true
    };

    let class = repository::get_class(&state.pool, class_id)
        .await
        .map_err(map_db_error)?
        .ok_or(StatusCode::NOT_FOUND)?;
    if is_professor
        && !repository::professor_belongs_to_class(&state.pool, &user.id, class.id)
            .await
            .map_err(map_db_error)?
    {
        return Err(StatusCode::FORBIDDEN);
    }

    let members = repository::class_members(&state.pool, class_id, member_role)
        .await
        .map_err(map_db_error)?
        .into_iter()
        .map(|member| ClassMemberResponse {
            id: member.id,
            username: member.username,
        })
        .collect();
    Ok(Json(members))
}

#[utoipa::path(
    patch,
    path = "/class/{id}",
    summary = "Renombrar clase parcialmente",
    description = "Actualiza el nombre de una clase. Solo los administradores pueden hacerlo; el nombre debe ser no vacío y único.",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    request_body = ClassRequest,
    responses(
        (status = 204, description = "Nombre actualizado"),
        (status = 400, description = "El nombre está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe una clase con ese identificador"),
        (status = 409, description = "Ya existe una clase con ese nombre")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Cambia el nombre de una clase usando `PATCH`.
///
/// Solo los administradores pueden renombrar clases. El nombre debe ser no
/// vacío y único; devuelve `404 Not Found` si la clase no existe.
pub async fn rename_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Json(request): Json<ClassRequest>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    rename_class_for_admin(&state, &user.id, id, request).await?;
    Ok(StatusCode::NO_CONTENT)
}

#[utoipa::path(
    put,
    path = "/class/{id}",
    summary = "Renombrar clase",
    description = "Reemplaza el nombre de una clase. Solo los administradores pueden hacerlo; el nombre debe ser no vacío y único.",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    request_body = ClassRequest,
    responses(
        (status = 204, description = "Nombre actualizado"),
        (status = 400, description = "El nombre está vacío"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe una clase con ese identificador"),
        (status = 409, description = "Ya existe una clase con ese nombre")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Cambia el nombre de una clase usando `PUT`.
///
/// En esta API, `PUT` y `PATCH` actualizan únicamente el nombre. Solo los
/// administradores pueden realizar la operación; el nombre debe ser no vacío
/// y único.
pub async fn update_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
    Json(request): Json<ClassRequest>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    rename_class_for_admin(&state, &user.id, id, request).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn rename_class_for_admin(
    state: &AppState,
    user_id: &str,
    id: i64,
    request: ClassRequest,
) -> Result<(), StatusCode> {
    require_admin(state, user_id).await?;
    let nombre = request.nombre.trim();
    if nombre.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    repository::rename_class(&state.pool, id, nombre)
        .await
        .map_err(map_db_error)
}

#[utoipa::path(
    delete,
    path = "/class/{id}",
    summary = "Eliminar clase",
    description = "Elimina una clase y sus asociaciones con alumnos y profesores. Solo los administradores pueden hacerlo.",
    params(("id" = i64, Path, description = "Identificador de la clase")),
    responses(
        (status = 204, description = "Clase eliminada"),
        (status = 401, description = "Falta autenticación"),
        (status = 403, description = "El solicitante no es administrador"),
        (status = 404, description = "No existe una clase con ese identificador")
    ),
    security(("bearerAuth" = [])),
    tag = "class"
)]
/// Elimina una clase por su identificador.
///
/// Solo los administradores pueden eliminar clases. Las asociaciones de
/// alumnos y profesores se eliminan junto con la clase.
pub async fn delete_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<i64>,
) -> Result<StatusCode, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    require_admin(&state, &user.id).await?;
    repository::delete_class(&state.pool, id)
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
        .routes(routes!(list_classes, create_class))
        .routes(routes!(get_class))
        .routes(routes!(
            get_class_professors,
            add_class_professors,
            remove_class_professors
        ))
        .routes(routes!(
            get_class_students,
            add_class_students,
            remove_class_students
        ))
        .routes(routes!(rename_class))
        .routes(routes!(update_class))
        .routes(routes!(delete_class))
        .merge(super::activities::router())
}
