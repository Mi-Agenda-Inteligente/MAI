//! Backend de autenticación contra la base de datos SQLite.
//!
//! Los usuarios se leen de la tabla `Tutor`:
//! - `Usuario`: nombre de usuario.
//! - `Contrasena`: hash argon2 de la contraseña.

use axum_login::{AuthnBackend, UserId};
use sqlx::SqlitePool;

use super::{
    model::{Credentials, User},
    password::verify_password,
};

/// Backend de autenticación. Se clona en cada petición, por eso el pool
/// de conexiones se guarda dentro (los pools de sqlx son baratos de clonar).
#[derive(Clone)]
pub struct Backend {
    pool: SqlitePool,
}

impl Backend {
    pub fn new(pool: SqlitePool) -> Self {
        Self { pool }
    }
}

#[derive(Debug, thiserror::Error)]
pub enum AuthError {
    #[error("error de base de datos: {0}")]
    Database(#[from] sqlx::Error),
}

impl AuthnBackend for Backend {
    type User = User;
    type Credentials = Credentials;
    type Error = AuthError;

    async fn authenticate(
        &self,
        credentials: Credentials,
    ) -> Result<Option<Self::User>, Self::Error> {
        let row = sqlx::query_as::<_, (i64, String, String)>(
            "SELECT idTutor, Usuario, Contrasena FROM Tutor WHERE Usuario = ?",
        )
        .bind(&credentials.username)
        .fetch_optional(&self.pool)
        .await?;

        let Some((id, username, password_hash)) = row else {
            return Ok(None);
        };

        if !verify_password(&credentials.password, &password_hash) {
            return Ok(None);
        }

        Ok(Some(User {
            id,
            username,
            password_hash,
        }))
    }

    async fn get_user(&self, user_id: &UserId<Self>) -> Result<Option<Self::User>, Self::Error> {
        let row = sqlx::query_as::<_, (i64, String, String)>(
            "SELECT idTutor, Usuario, Contrasena FROM Tutor WHERE idTutor = ?",
        )
        .bind(user_id)
        .fetch_optional(&self.pool)
        .await?;

        Ok(row.map(|(id, username, password_hash)| User {
            id,
            username,
            password_hash,
        }))
    }
}
