//! User backend for `axum-login`.

use super::{dto::Credentials, entity::User, password::verify_password, repository};
use crate::admin;

use axum_login::{AuthUser, AuthnBackend, UserId};
use sqlx::SqlitePool;

#[derive(Clone)]
/// Backend de autenticación que consulta usuarios en SQLite.
pub struct Backend {
    pool: SqlitePool,
}

impl Backend {
    /// Crea un backend usando el pool de SQLite indicado.
    ///
    /// # Ejemplos
    ///
    /// Durante el arranque, el backend se crea con el pool que comparte la
    /// aplicación y se entrega a la capa de autenticación:
    ///
    /// ```no_run
    /// # async fn run() -> anyhow::Result<()> {
    /// let pool = api::db::connect().await?;
    /// let backend = api::auth::backend::Backend::new(pool);
    /// let _ = backend;
    /// # Ok(())
    /// # }
    /// ```
    pub fn new(pool: SqlitePool) -> Self {
        Self { pool }
    }

    /// Comprueba si el usuario tiene el rol indicado.
    ///
    /// # Errores
    ///
    /// Devuelve un error de E/S si falla la consulta al repositorio.
    pub async fn has_role(
        &self,
        user_id: i64,
        role: crate::auth::UserRole,
    ) -> Result<bool, std::io::Error> {
        repository::has_role(&self.pool, user_id, role)
            .await
            .map_err(std::io::Error::other)
    }

    pub async fn create_user(
        &self,
        user_data: admin::dto::NewUserRequest,
    ) -> anyhow::Result<admin::dto::NewUserResponse> {
        Ok(admin::dto::NewUserResponse {
            id: "SIN IMPLEMENTAR".to_string(),
        })
    }
}

impl AuthUser for User {
    type Id = i64;

    fn id(&self) -> Self::Id {
        self.id
    }

    fn session_auth_hash(&self) -> &[u8] {
        self.password_hash.as_bytes()
    }
}

impl AuthnBackend for Backend {
    type User = User;
    type Credentials = Credentials;
    type Error = std::io::Error;

    async fn authenticate(
        &self,
        credentials: Self::Credentials,
    ) -> Result<Option<Self::User>, Self::Error> {
        let Some(user) = repository::find_by_username(&self.pool, &credentials.username)
            .await
            .map_err(std::io::Error::other)?
        else {
            return Ok(None);
        };

        Ok(verify_password(&credentials.password, &user.password_hash).then_some(user))
    }

    async fn get_user(&self, user_id: &UserId<Self>) -> Result<Option<Self::User>, Self::Error> {
        repository::find_by_id(&self.pool, *user_id)
            .await
            .map_err(std::io::Error::other)
    }
}

#[cfg(test)]
/// Tests unitarios del backend de autenticación.
mod tests {
    use sqlx::{SqlitePool, sqlite::SqlitePoolOptions};

    use axum_login::AuthnBackend;

    use super::Backend;
    use crate::auth::{dto::Credentials, password::hash_password};

    async fn backend() -> Backend {
        let pool: SqlitePool = SqlitePoolOptions::new()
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

        let password_hash = hash_password("secret").expect("hashing should succeed");
        sqlx::query("INSERT INTO Usuario (Usuario, Contrasena) VALUES (?, ?)")
            .bind("admin")
            .bind(password_hash)
            .execute(&pool)
            .await
            .expect("user should be inserted");
        sqlx::query("INSERT INTO Administrador (idTutor) VALUES (1)")
            .execute(&pool)
            .await
            .expect("administrator should be inserted");

        Backend::new(pool)
    }

    #[tokio::test]
    /// Comprueba la autenticación con credenciales válidas.
    async fn authenticate_returns_the_user_for_valid_credentials() {
        let backend = backend().await;

        let user = backend
            .authenticate(Credentials {
                username: "admin".to_owned(),
                password: "secret".to_owned(),
            })
            .await
            .expect("authentication should succeed")
            .expect("credentials should be valid");

        assert_eq!(user.id, 1);
        assert_eq!(user.username, "admin");
    }

    #[tokio::test]
    /// Comprueba que las credenciales incorrectas no autentican al usuario.
    async fn authenticate_rejects_invalid_credentials() {
        let backend = backend().await;

        assert!(
            backend
                .authenticate(Credentials {
                    username: "admin".to_owned(),
                    password: "wrong".to_owned(),
                })
                .await
                .expect("authentication should succeed")
                .is_none()
        );
    }

    #[tokio::test]
    /// Comprueba la recuperación del usuario y su rol de administrador.
    async fn get_user_and_is_admin_use_the_user_id() {
        let backend = backend().await;

        let user = backend
            .get_user(&1)
            .await
            .expect("user lookup should succeed")
            .expect("user should exist");

        assert_eq!(user.username, "admin");
        assert!(
            backend
                .has_role(user.id, crate::auth::UserRole::Admin)
                .await
                .expect("role lookup should succeed")
        );
        assert!(
            !backend
                .has_role(2, crate::auth::UserRole::Admin)
                .await
                .expect("role lookup should succeed")
        );
    }
}
