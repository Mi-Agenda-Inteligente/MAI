//! Modelos de la API de autenticación.

use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

/// Credenciales que envía el cliente en `POST /auth/login`.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct Credentials {
    /// Nombre de usuario.
    pub username: String,
    /// Contraseña en texto recibida por HTTPS.
    pub password: String,
}

/// Respuesta de `POST /auth/login`.
///
/// # Ejemplos
///
/// El handler devuelve este modelo después de crear la sesión para que el
/// cliente pueda enviar el token en las siguientes peticiones:
///
/// ```text
/// # use api::auth::dto::LoginResponse;
/// let response = LoginResponse {
///     token: "token-de-sesion".to_owned(),
///     token_type: "Bearer".to_owned(),
/// };
/// assert_eq!(response.token_type, "Bearer");
/// ```
#[derive(Debug, Deserialize, Serialize, ToSchema)]
pub struct LoginResponse {
    /// Token Bearer opaco que debe enviarse en `Authorization`.
    pub token: String,
    #[serde(rename = "tokenType")]
    pub token_type: String,
}

/// Respuesta de `GET /auth/me`.
///
/// # Ejemplos
///
/// El handler construye esta respuesta cuando el cliente presenta un token
/// válido en `Authorization`:
///
/// ```text
/// # use api::auth::dto::MeResponse;
/// let response = MeResponse {
///     id: "user-uuid".to_owned(),
///     username: "admin".to_owned(),
///     is_admin: true,
/// };
/// assert!(response.is_admin);
/// ```
#[derive(Debug, Serialize, ToSchema)]
pub struct MeResponse {
    /// Identificador del usuario autenticado.
    pub id: String,
    /// Nombre del usuario autenticado.
    pub username: String,
    #[serde(rename = "isAdmin")]
    pub is_admin: bool,
}
