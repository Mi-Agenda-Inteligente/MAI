//! User backend for `axum-login`.

use super::{dto::Credentials, entity::User, password::verify_password};
use crate::db::auth as repository;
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
    /// # async fn run() -> Result<(), Box<dyn std::error::Error>> {
    /// let pool = api::db::connect().await?;
    /// let backend = api::auth::backend::Backend::new(pool);
    /// let _ = backend;
    /// # Ok(())
    /// # }
    /// ```
    pub fn new(pool: SqlitePool) -> Self {
        Self { pool }
    }
}

impl AuthUser for User {
    type Id = String;

    fn id(&self) -> Self::Id {
        self.id.clone()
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
        repository::find_by_id(&self.pool, user_id)
            .await
            .map_err(std::io::Error::other)
    }
}
