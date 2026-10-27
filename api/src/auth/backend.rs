//! User backend for `axum-login`.

use axum_login::{AuthUser, AuthnBackend, UserId};
use sqlx::SqlitePool;

use super::{
    model::{Credentials, User},
    password::verifyPassword,
    repository,
};

#[derive(Clone)]
pub struct Backend {
    pool: SqlitePool,
}

impl Backend {
    pub fn new(pool: SqlitePool) -> Self {
        Self { pool }
    }

    pub async fn isAdmin(&self, userId: i64) -> Result<bool, std::io::Error> {
        repository::isAdmin(&self.pool, userId)
            .await
            .map_err(std::io::Error::other)
    }
}

impl AuthUser for User {
    type Id = i64;

    fn id(&self) -> Self::Id {
        self.id
    }

    fn session_auth_hash(&self) -> &[u8] {
        self.passwordHash.as_bytes()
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
        let Some(user) = repository::findByUsername(&self.pool, &credentials.username)
            .await
            .map_err(std::io::Error::other)?
        else {
            return Ok(None);
        };

        Ok(verifyPassword(&credentials.password, &user.passwordHash).then_some(user))
    }

    async fn get_user(&self, userId: &UserId<Self>) -> Result<Option<Self::User>, Self::Error> {
        repository::findById(&self.pool, *userId)
            .await
            .map_err(std::io::Error::other)
    }
}
