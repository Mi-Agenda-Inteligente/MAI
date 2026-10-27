//! Modelos de autenticación: usuario, credenciales y DTOs.

use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

/// Usuario de la tabla `Tutor`, con lo necesario para validar el login.
#[derive(Debug, Clone)]
pub struct User {
    pub id: i64,
    pub username: String,
    /// Hash argon2 de la contraseña (nunca la contraseña en claro).
    pub passwordHash: String,
}

/// Credenciales que envía el cliente en `POST /auth/login`.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct Credentials {
    pub username: String,
    pub password: String,
}

/// Respuesta de `POST /auth/login`.
#[derive(Debug, Serialize, ToSchema)]
pub struct LoginResponse {
    pub token: String,
    pub tokenType: String,
    /// Segundos que dura la sesión sin actividad.
    pub expiresIn: u64,
}

/// Respuesta de `GET /auth/me`.
#[derive(Debug, Serialize, ToSchema)]
pub struct MeResponse {
    pub id: i64,
    pub username: String,
    pub isAdmin: bool,
}
