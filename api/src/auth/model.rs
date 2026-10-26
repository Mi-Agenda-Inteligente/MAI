//! Modelos de autenticación: usuario, credenciales y respuesta pública.

use axum_login::AuthUser;
use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

/// Usuario autenticable por `axum-login`.
#[derive(Debug, Clone)]
pub struct User {
    pub id: i64,
    pub username: String,
    /// Hash argon2 de la contraseña (nunca la contraseña en claro).
    pub password_hash: String,
}

impl AuthUser for User {
    type Id = i64;

    fn id(&self) -> Self::Id {
        self.id
    }

    /// Si cambia el hash de la contraseña, las sesiones existentes se invalidan.
    fn session_auth_hash(&self) -> &[u8] {
        self.password_hash.as_bytes()
    }
}

/// Credenciales que envía el cliente en `POST /auth/login`.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct Credentials {
    pub username: String,
    pub password: String,
}

/// Datos del usuario autenticado que se devuelven al cliente.
#[derive(Debug, Serialize, ToSchema)]
pub struct MeResponse {
    pub id: i64,
    pub username: String,
}
