//! SQLite user access (the `Usuario` table).

use sqlx::SqlitePool;
use thiserror::Error;

use crate::auth::entity::{User, UserRole};

#[derive(Debug, Error)]
pub enum AuthDbError {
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
/// # async fn login_lookup() -> anyhow::Result<()> {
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
/// # async fn restore_user() -> anyhow::Result<()> {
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
/// # async fn authorize_admin() -> anyhow::Result<()> {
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
    let sql = format!(
        "SELECT EXISTS(
            SELECT 1 FROM {} WHERE idTutor = ?
        )",
        role
    );
    sqlx::query_scalar(&sql)
        .bind(user_id)
        .fetch_one(pool)
        .await
        .map_err(AuthDbError::from)
}

#[cfg(test)]
/// Tests unitarios de las consultas de usuarios y administradores.
mod tests {
    use sqlx::{SqlitePool, sqlite::SqlitePoolOptions};

    use super::{UserRole, find_by_id, find_by_username, has_role};

    async fn database() -> SqlitePool {
        let pool = SqlitePoolOptions::new()
            .max_connections(1)
            .connect("sqlite::memory:")
            .await
            .expect("database should be available");

        sqlx::raw_sql(
            "CREATE TABLE Usuario (
            uuid TEXT PRIMARY KEY,
            Usuario TEXT UNIQUE NOT NULL,
            Contrasena TEXT NOT NULL
        );
        CREATE TABLE Administrador (
            idTutor TEXT PRIMARY KEY
        );",
        )
        .execute(&pool)
        .await
        .expect("tables should be created");

        sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
            .bind("admin")
            .bind("admin")
            .bind("hash")
            .execute(&pool)
            .await
            .expect("user should be inserted");
        sqlx::query("INSERT INTO Administrador (idTutor) VALUES ('admin')")
            .execute(&pool)
            .await
            .expect("administrator should be inserted");

        pool
    }

    #[tokio::test]
    /// Comprueba la búsqueda de un usuario por nombre.
    async fn find_by_username_returns_the_matching_user() {
        let pool = database().await;

        let user = find_by_username(&pool, "admin")
            .await
            .expect("query should succeed")
            .expect("user should exist");

        assert_eq!(user.id, "admin");
        assert_eq!(user.username, "admin");
        assert_eq!(user.password_hash, "hash");
    }

    #[tokio::test]
    /// Comprueba que un nombre desconocido no devuelve ningún usuario.
    async fn find_by_username_returns_none_for_unknown_users() {
        let pool = database().await;

        assert!(
            find_by_username(&pool, "unknown")
                .await
                .expect("query should succeed")
                .is_none()
        );
    }

    #[tokio::test]
    /// Comprueba la búsqueda de un usuario por identificador.
    async fn find_by_id_returns_the_matching_user() {
        let pool = database().await;

        assert_eq!(
            find_by_id(&pool, "admin")
                .await
                .expect("query should succeed")
                .expect("user should exist")
                .username,
            "admin"
        );
    }

    #[tokio::test]
    /// Comprueba la pertenencia de un usuario a la tabla `Administrador`.
    async fn has_role_matches_the_administrator_table() {
        let pool = database().await;

        assert!(
            has_role(&pool, "admin", UserRole::Admin)
                .await
                .expect("query should succeed")
        );
        assert!(
            !has_role(&pool, "missing", UserRole::Admin)
                .await
                .expect("query should succeed")
        );
    }
}
