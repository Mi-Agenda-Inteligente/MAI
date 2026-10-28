//! SQLite user access (the `Usuario` table).

use anyhow::{Context, Result};
use sqlx::SqlitePool;

use super::entity::{User, UserRole};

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
/// let user = api::auth::repository::find_by_username(&pool, "admin").await?;
/// assert!(user.is_some());
/// # Ok(())
/// # }
/// ```
pub async fn find_by_username(pool: &SqlitePool, username: &str) -> Result<Option<User>> {
    let row = sqlx::query_as::<_, (i64, String, String)>(
        "SELECT id, Usuario, Contrasena FROM Usuario WHERE Usuario = ?",
    )
    .bind(username)
    .fetch_optional(pool)
    .await
    .with_context(|| format!("no se pudo buscar el usuario {username}"))?;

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
/// let user = api::auth::repository::find_by_id(&pool, 1).await?;
/// let _user = user;
/// # Ok(())
/// # }
/// ```
pub async fn find_by_id(pool: &SqlitePool, id: i64) -> Result<Option<User>> {
    let row = sqlx::query_as::<_, (i64, String, String)>(
        "SELECT id, Usuario, Contrasena FROM Usuario WHERE id = ?",
    )
    .bind(id)
    .fetch_optional(pool)
    .await
    .with_context(|| format!("no se pudo buscar el usuario {id}"))?;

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
/// let allowed = api::auth::repository::has_role(
///     &pool,
///     1,
///     api::auth::UserRole::Admin,
/// ).await?;
/// let _allowed = allowed;
/// # Ok(())
/// # }
/// ```
pub async fn has_role(pool: &SqlitePool, user_id: i64, role: UserRole) -> Result<bool> {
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
        .with_context(|| format!("no se pudo comprobar si el usuario {user_id} es tutor"))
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
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            Usuario TEXT UNIQUE NOT NULL,
            Contrasena TEXT NOT NULL
        );
        CREATE TABLE Administrador (
            idTutor INTEGER PRIMARY KEY
        );",
        )
        .execute(&pool)
        .await
        .expect("tables should be created");

        sqlx::query("INSERT INTO Usuario (Usuario, Contrasena) VALUES (?, ?)")
            .bind("admin")
            .bind("hash")
            .execute(&pool)
            .await
            .expect("user should be inserted");
        sqlx::query("INSERT INTO Administrador (idTutor) VALUES (1)")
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

        assert_eq!(user.id, 1);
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
            find_by_id(&pool, 1)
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
            has_role(&pool, 1, UserRole::Admin)
                .await
                .expect("query should succeed")
        );
        assert!(
            !has_role(&pool, 2, UserRole::Admin)
                .await
                .expect("query should succeed")
        );
    }
}
