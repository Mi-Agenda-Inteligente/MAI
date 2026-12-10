use axum::{
    Json,
    extract::{Path, Query, State},
    http::StatusCode,
};
use axum_login::AuthSession;
use utoipa_axum::{router::OpenApiRouter, routes};

use crate::{
    AppState,
    auth::{
        backend::Backend,
        password::{hash_password, verify_password},
    },
    crypto::encrypt,
};

use super::dto::{
    ChangePasswordRequest, ChangeRoleRequest, GetUserResponse, GetUsersQuery, GetUsersResponse,
    NewUserRequest, UpdateUserRequest,
};
use crate::db::{alum, auth as auth_repository, users as repository};

/// Creación de usuarios
///
/// Los administradores pueden crear usuarios con cualquier rol. Los profesores
/// solo pueden crear alumnos, que se asignan automáticamente a su tutoría.

#[utoipa::path(
    post,
    path = "/users",
    request_body = NewUserRequest,
    responses(
        (status = 200),
        (status = 400, description = "El nombre o la contraseña no son válidos"),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no puede crear usuarios con ese rol"),
        (status = 409, description = "El nombre de usuario ya está registrado")
    ),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn create_user(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Json(mut user_data): Json<NewUserRequest>,
) -> Result<(), StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    let is_professor =
        auth_repository::has_role(&state.pool, &user.id, crate::auth::UserRole::Profesor)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    let role = user_data.role.unwrap_or(crate::auth::UserRole::Alumno);

    if !is_admin && (!is_professor || !matches!(role, crate::auth::UserRole::Alumno)) {
        return Err(StatusCode::FORBIDDEN);
    }
    if user_data.username.trim().is_empty() || user_data.password.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }
    let tutor_id = (is_professor && !is_admin).then_some(user.id.as_str());

    user_data.password = hash_password(&user_data.password).map_err(|_| StatusCode::BAD_REQUEST)?;
    let encrypted_photo = user_data
        .foto
        .as_deref()
        .map(|photo| encrypt(photo, &state.encryption_key))
        .transpose()
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    repository::create_user_with_options(
        &state.pool,
        &user_data.username,
        &user_data.password,
        encrypted_photo,
        role,
        tutor_id,
        user_data.opciones_accesibilidad,
        user_data.opciones_personalizacion,
    )
    .await
    .map_err(|error| match error {
        repository::AdminDbError::Database(sqlx::Error::Database(error))
            if error.is_unique_violation() =>
        {
            StatusCode::CONFLICT
        }
        repository::AdminDbError::Database(_)
        | repository::AdminDbError::Classes(_)
        | repository::AdminDbError::UnknownRole { .. } => StatusCode::INTERNAL_SERVER_ERROR,
    })?;

    Ok(())
}

/// Listado de usuarios
///
/// Lista los usuarios y permite filtrar el resultado por nombre de usuario y
/// rol. Solo pueden acceder los administradores.
#[utoipa::path(
    get,
    path = "/users",
    params(GetUsersQuery),
    responses(
        (status = 200, body = [GetUsersResponse]),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no es administrador")
    ),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn get_users(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Query(query): Query<GetUsersQuery>,
) -> Result<Json<Vec<GetUsersResponse>>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }

    let users = repository::get_users(&state.pool, query.username.as_deref(), query.role)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .into_iter()
        .map(|user| {
            Ok(GetUsersResponse {
                id: user.id,
                username: user.username,
                role: user.role,
                classes: user.classes,
            })
        })
        .collect::<Result<Vec<_>, StatusCode>>()?;

    Ok(Json(users))
}

/// Consulta de un usuario
///
/// El propio usuario, un administrador o un tutor del alumno pueden consultar
/// sus datos.
#[utoipa::path(
    get,
    path = "/users/{id}",
    params(("id" = String, Path, description = "Identificador del usuario")),
    responses(
        (status = 200, body = GetUserResponse),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no puede consultar este usuario"),
        (status = 404, description = "Usuario no encontrado")
    ),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn get_user(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
) -> Result<Json<GetUserResponse>, StatusCode> {
    let user = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &user.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    if !is_admin && user.id != id {
        let is_tutor = crate::db::alum::is_tutor_of(&state.pool, &user.id, &id)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
        if !is_tutor {
            return Err(StatusCode::FORBIDDEN);
        }
    }

    let user = repository::get_user(&state.pool, &id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .ok_or(StatusCode::NOT_FOUND)?;
    let foto = user
        .foto
        .as_deref()
        .map(|photo| crate::crypto::decrypt(photo, &state.encryption_key))
        .transpose()
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(Json(GetUserResponse {
        id: user.id,
        username: user.username,
        role: user.role,
        classes: user.classes,
        foto,
        opciones_accesibilidad: user.opciones_accesibilidad,
        opciones_personalizacion: user.opciones_personalizacion,
    }))
}

/// Actualización de datos de un usuario
///
/// Actualiza el perfil y las opciones de accesibilidad y personalización
/// según los datos proporcionados y los permisos del solicitante.
/// Los alumnos solo pueden cambiar sus propias opciones de personalización.
#[utoipa::path(
    post,
    path = "/users/{id}",
    params(("id" = String, Path, description = "Identificador del usuario")),
    request_body = UpdateUserRequest,
    responses(
        (status = 204),
        (status = 400, description = "El nombre de usuario no es válido"),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no puede editar este usuario"),
        (status = 404, description = "Usuario no encontrado")
    ),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn update_user(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
    Json(user_data): Json<UpdateUserRequest>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let target = repository::get_user(&state.pool, &id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .ok_or(StatusCode::NOT_FOUND)?;
    let is_admin = auth_repository::has_role(&state.pool, &actor.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    // Un tutor puede modificar a sus propios alumnos tutorizados.
    let is_tutor_of_target = alum::is_tutor_of(&state.pool, &actor.id, &id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    let is_student_self = actor.id == id && matches!(target.role, crate::auth::UserRole::Alumno);
    let can_edit_own_personalization = is_student_self
        && user_data.opciones_personalizacion.is_some()
        && user_data.opciones_accesibilidad.is_none()
        && user_data.username.is_none()
        && user_data.foto.is_none();
    let can_edit = is_admin
        || (actor.id == id && !matches!(target.role, crate::auth::UserRole::Alumno))
        || (is_tutor_of_target && matches!(target.role, crate::auth::UserRole::Alumno))
        || can_edit_own_personalization;

    if !can_edit {
        return Err(StatusCode::FORBIDDEN);
    }
    if user_data
        .username
        .as_deref()
        .is_some_and(|username| username.trim().is_empty())
    {
        return Err(StatusCode::BAD_REQUEST);
    }

    let encrypted_photo = user_data
        .foto
        .as_deref()
        .map(|photo| encrypt(photo, &state.encryption_key))
        .transpose()
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    repository::update_user_with_options(
        &state.pool,
        &id,
        user_data.username.as_deref(),
        encrypted_photo.as_deref(),
        user_data.opciones_accesibilidad,
        user_data.opciones_personalizacion,
        target.role,
    )
    .await
    .map_err(|error| match error {
        repository::AdminDbError::Database(sqlx::Error::Database(error))
            if error.is_unique_violation() =>
        {
            StatusCode::CONFLICT
        }
        repository::AdminDbError::Database(_)
        | repository::AdminDbError::Classes(_)
        | repository::AdminDbError::UnknownRole { .. } => StatusCode::INTERNAL_SERVER_ERROR,
    })?;

    Ok(StatusCode::NO_CONTENT)
}

/// Cambio de contraseña
///
/// El propio usuario debe indicar su contraseña actual; un administrador puede
/// cambiarla sin proporcionarla.
#[utoipa::path(
    post,
    path = "/users/{id}/password",
    params(("id" = String, Path, description = "Identificador del usuario")),
    request_body = ChangePasswordRequest,
    responses(
        (status = 204),
        (status = 400, description = "La contraseña actual no es válida o falta"),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no puede cambiar esta contraseña"),
        (status = 404, description = "Usuario no encontrado")
    ),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn change_password(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
    Json(password_data): Json<ChangePasswordRequest>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let target = auth_repository::find_by_id(&state.pool, &id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .ok_or(StatusCode::NOT_FOUND)?;
    let is_admin = auth_repository::has_role(&state.pool, &actor.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    if !is_admin && actor.id != id {
        return Err(StatusCode::FORBIDDEN);
    }
    if password_data.new_password.is_empty() {
        return Err(StatusCode::BAD_REQUEST);
    }

    if !is_admin {
        let Some(current_password) = password_data.current_password.as_deref() else {
            return Err(StatusCode::BAD_REQUEST);
        };
        if !verify_password(current_password, &target.password_hash) {
            return Err(StatusCode::BAD_REQUEST);
        }
    }

    let password_hash =
        hash_password(&password_data.new_password).map_err(|_| StatusCode::BAD_REQUEST)?;
    repository::update_password(&state.pool, &id, &password_hash)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;

    Ok(StatusCode::NO_CONTENT)
}

/// Cambio de rol
///
/// Solo un administrador puede cambiar el rol. El cambio elimina las
/// relaciones de clase del rol anterior y crea únicamente la relación del
/// nuevo rol, sin asignar ninguna clase.
#[utoipa::path(
    post,
    path = "/users/{id}/role",
    params(("id" = String, Path, description = "Identificador del usuario")),
    request_body = ChangeRoleRequest,
    responses(
        (status = 204),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no es administrador"),
        (status = 404, description = "Usuario no encontrado"),
        (status = 409, description = "El cambio dejaría al sistema sin administradores"),
    ),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn change_role(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
    Json(role_data): Json<ChangeRoleRequest>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &actor.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }

    repository::update_role(&state.pool, &id, role_data.role)
        .await
        .map_err(|error| match error {
            repository::UpdateRoleError::LastAdministrator => StatusCode::CONFLICT,
            repository::UpdateRoleError::UserNotFound => StatusCode::NOT_FOUND,
            repository::UpdateRoleError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
        })?;

    Ok(StatusCode::NO_CONTENT)
}

/// Añadir un usuario a una clase
///
/// Solo los administradores pueden asignar alumnos y profesores.
#[utoipa::path(
    post,
    path = "/users/{id}/classes/{class_id}",
    params(
        ("id" = String, Path, description = "Identificador del usuario"),
        ("class_id" = i64, Path, description = "Identificador de la clase")
    ),
    responses(
        (status = 204),
        (status = 401),
        (status = 403),
        (status = 404),
        (status = 422)
    ),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn add_user_to_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path((id, class_id)): Path<(String, i64)>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let role = authorize_user_class_change(&state, &actor.id, &id).await?;
    crate::db::classes::add_user_to_class(&state.pool, &id, role, class_id)
        .await
        .map_err(map_class_assignment_error)?;
    Ok(StatusCode::NO_CONTENT)
}

/// Quitar un usuario de una clase
#[utoipa::path(
    delete,
    path = "/users/{id}/classes/{class_id}",
    params(
        ("id" = String, Path, description = "Identificador del usuario"),
        ("class_id" = i64, Path, description = "Identificador de la clase")
    ),
    responses((status = 204), (status = 401), (status = 403), (status = 404), (status = 422)),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn remove_user_from_class(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path((id, class_id)): Path<(String, i64)>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let role = authorize_user_class_change(&state, &actor.id, &id).await?;
    crate::db::classes::remove_user_from_class(&state.pool, &id, role, class_id)
        .await
        .map_err(map_class_assignment_error)?;
    Ok(StatusCode::NO_CONTENT)
}

async fn authorize_user_class_change(
    state: &AppState,
    actor_id: &str,
    target_id: &str,
) -> Result<crate::auth::UserRole, StatusCode> {
    let is_admin = auth_repository::has_role(&state.pool, actor_id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }

    let target = repository::get_user(&state.pool, target_id)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        .ok_or(StatusCode::NOT_FOUND)?;
    if !matches!(
        target.role,
        crate::auth::UserRole::Alumno | crate::auth::UserRole::Profesor
    ) {
        return Err(StatusCode::UNPROCESSABLE_ENTITY);
    }
    Ok(target.role)
}

fn map_class_assignment_error(error: crate::db::classes::ClassDbError) -> StatusCode {
    match error {
        crate::db::classes::ClassDbError::NotFound => StatusCode::NOT_FOUND,
        crate::db::classes::ClassDbError::MemberNotFound => StatusCode::NOT_FOUND,
        crate::db::classes::ClassDbError::WrongMemberRole => StatusCode::UNPROCESSABLE_ENTITY,
        crate::db::classes::ClassDbError::UnsupportedRole => StatusCode::UNPROCESSABLE_ENTITY,
        crate::db::classes::ClassDbError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
    }
}

/// Añadir un usuario a una lista de clases.
#[utoipa::path(
    post,
    path = "/users/{id}/classes",
    params(("id" = String, Path, description = "Identificador del usuario")),
    request_body = Vec<i64>,
    responses((status = 204), (status = 401), (status = 403), (status = 404), (status = 422)),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn add_user_to_classes(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
    Json(class_ids): Json<Vec<i64>>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let role = authorize_user_class_change(&state, &actor.id, &id).await?;
    crate::db::classes::add_user_to_classes(&state.pool, &id, role, &class_ids)
        .await
        .map_err(map_class_assignment_error)?;
    Ok(StatusCode::NO_CONTENT)
}

/// Quitar un usuario de todas sus clases.
#[utoipa::path(
    delete,
    path = "/users/{id}/classes",
    params(("id" = String, Path, description = "Identificador del usuario")),
    responses((status = 204), (status = 401), (status = 403), (status = 404), (status = 422)),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn remove_user_from_all_classes(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let role = authorize_user_class_change(&state, &actor.id, &id).await?;
    crate::db::classes::remove_user_from_all_classes(&state.pool, &id, role)
        .await
        .map_err(map_class_assignment_error)?;
    Ok(StatusCode::NO_CONTENT)
}

/// Eliminación de una cuenta de usuario
///
/// Solo un administrador puede eliminar cuentas. No se puede eliminar la
/// última cuenta de administrador. La sesión del usuario eliminado deja de
/// ser válida automáticamente.
#[utoipa::path(
    delete,
    path = "/users/{id}",
    params(("id" = String, Path, description = "Identificador del usuario")),
    responses(
        (status = 204),
        (status = 401, description = "Token ausente, inválido o caducado"),
        (status = 403, description = "El usuario no es administrador"),
        (status = 404, description = "Usuario no encontrado"),
        (status = 409, description = "No se puede eliminar el último administrador")
    ),
    security(("bearerAuth" = [])),
    tag = "users"
)]
pub async fn delete_user(
    auth_session: AuthSession<Backend>,
    State(state): State<AppState>,
    Path(id): Path<String>,
) -> Result<StatusCode, StatusCode> {
    let actor = auth_session.user.ok_or(StatusCode::UNAUTHORIZED)?;
    let is_admin = auth_repository::has_role(&state.pool, &actor.id, crate::auth::UserRole::Admin)
        .await
        .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !is_admin {
        return Err(StatusCode::FORBIDDEN);
    }

    repository::delete_user(&state.pool, &id)
        .await
        .map_err(|error| match error {
            repository::DeleteUserError::UserNotFound => StatusCode::NOT_FOUND,
            repository::DeleteUserError::LastAdministrator => StatusCode::CONFLICT,
            repository::DeleteUserError::Database(_) => StatusCode::INTERNAL_SERVER_ERROR,
        })?;

    Ok(StatusCode::NO_CONTENT)
}

pub fn router() -> OpenApiRouter<AppState> {
    OpenApiRouter::new()
        .routes(routes!(create_user))
        .routes(routes!(get_users))
        .routes(routes!(get_user))
        .routes(routes!(update_user))
        .routes(routes!(delete_user))
        .routes(routes!(change_password))
        .routes(routes!(change_role))
        .routes(routes!(add_user_to_classes))
        .routes(routes!(remove_user_from_all_classes))
        .routes(routes!(add_user_to_class))
        .routes(routes!(remove_user_from_class))
}
