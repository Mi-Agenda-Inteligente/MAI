//! Backend de usuarios para `axum-login`.

use axum_login::{AuthUser, AuthnBackend, UserId};
use sqlx::SqlitePool;

use super::{
    model::{Credentials, User},
    password::verify_password,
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
