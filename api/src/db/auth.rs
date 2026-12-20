//! SQLite user access (the `Usuario` table).

use sqlx::SqlitePool;
use thiserror::Error;

use crate::auth::entity::{User, UserRole};

/// Errores al consultar la tabla de usuarios de autenticación.
#[derive(Debug, Error)]
pub enum AuthDbError {
    /// SQLite devolvió un error al ejecutar la consulta.
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
}

/// Finds a user by username.
///
/// # Errores
///
/// Devuelve un error si SQLite no puede ejecutar la consulta.
///
/// # Ejemplos
///
/// El backend usa esta consulta durante `POST /auth/login` para recuperar el
/// hash que después verifica contra la contraseña recibida:
///
/// ```no_run
/// # async fn login_lookup() -> Result<(), Box<dyn std::error::Error>> {
/// let pool = api::db::connect().await?;
/// let user = api::db::auth::find_by_username(&pool, "admin").await?;
/// assert!(user.is_some());
/// # Ok(())
/// # }
/// ```
pub async fn find_by_username(
    pool: &SqlitePool,
    username: &str,
) -> std::result::Result<Option<User>, AuthDbError> {
    let row = sqlx::query_as::<_, (String, String, String)>(
        "SELECT uuid, Usuario, Contrasena FROM Usuario WHERE Usuario = ?",
    )
    .bind(username)
    .fetch_optional(pool)
    .await?;

    Ok(row.map(|(id, username, password_hash)| User {
        id,
        username,
        password_hash,
    }))
}

/// Finds a user by ID.
///
/// # Errores
///
/// Devuelve un error si SQLite no puede ejecutar la consulta.
///
/// # Ejemplos
///
/// `axum-login` usa esta operación al reconstruir la identidad de una
/// petición que ya trae una sesión válida:
///
/// ```no_run
/// # async fn restore_user() -> Result<(), Box<dyn std::error::Error>> {
/// let pool = api::db::connect().await?;
/// let user = api::db::auth::find_by_id(&pool, "user-uuid").await?;
/// let _user = user;
/// # Ok(())
/// # }
/// ```
pub async fn find_by_id(
    pool: &SqlitePool,
    id: &str,
) -> std::result::Result<Option<User>, AuthDbError> {
    let row = sqlx::query_as::<_, (String, String, String)>(
        "SELECT uuid, Usuario, Contrasena FROM Usuario WHERE uuid = ?",
    )
    .bind(id)
    .fetch_optional(pool)
    .await?;

    Ok(row.map(|(id, username, password_hash)| User {
        id,
        username,
        password_hash,
    }))
}

/// Comprueba si un usuario tiene el rol `role`.
///
/// # Errores
///
/// Devuelve un error si la tabla asociada al rol no existe o SQLite no puede
/// ejecutar la consulta.
///
/// # Ejemplos
///
/// Un handler protegido puede usar esta consulta antes de ejecutar una
/// operación exclusiva para administradores:
///
/// ```no_run
/// # async fn authorize_admin() -> Result<(), Box<dyn std::error::Error>> {
/// let pool = api::db::connect().await?;
/// let allowed = api::db::auth::has_role(
///     &pool,
///     "user-uuid",
///     api::auth::UserRole::Admin,
/// ).await?;
/// let _allowed = allowed;
/// # Ok(())
/// # }
/// ```
pub async fn has_role(
    pool: &SqlitePool,
    user_id: &str,
    role: UserRole,
) -> std::result::Result<bool, AuthDbError> {
    let (table, id_column) = match role {
        UserRole::Alumno => ("Alumno", "idAlum"),
        UserRole::Admin => ("Administrador", "idTutor"),
        UserRole::Profesor => ("Profesor", "idTutor"),
        UserRole::Familiar => ("Familiar", "idTutor"),
    };
    let sql = format!("SELECT EXISTS(SELECT 1 FROM {table} WHERE {id_column} = ?)");
    sqlx::query_scalar(&sql)
        .bind(user_id)
        .fetch_one(pool)
        .await
        .map_err(AuthDbError::from)
}
