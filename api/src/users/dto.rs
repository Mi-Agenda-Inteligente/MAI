//! Modelos de la API de usuarios.

use serde::{Deserialize, Serialize};
use serde_with::{base64::Base64, serde_as};
use utoipa::{IntoParams, ToSchema};

use crate::alum::dto::{OpcionesAccesibilidad, OpcionesPersonalizacion};

/// Datos enviados por los endpoints de usuarios.
#[serde_as]
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct NewUserRequest {
    /// Nombre de usuario.
    pub username: String,
    /// Contraseña en texto recibida por HTTPS.
    pub password: String,
    /// Rol del usuario que se va a crear. Si se omite, se usa `Alumno`.
    pub role: Option<crate::auth::UserRole>,
    /// Foto de perfil opcional codificada en base64.
    #[serde_as(as = "Option<Base64>")]
    #[schema(value_type = Option<String>, content_encoding = "base64")]
    pub foto: Option<Vec<u8>>,
    /// Opciones de accesibilidad opcionales para un alumno.
    #[serde(
        default,
        alias = "opcionesAccesibilidad",
        alias = "accessibility_options",
        alias = "accessibilityOptions"
    )]
    pub opciones_accesibilidad: Option<OpcionesAccesibilidad>,
    /// Opciones de personalización opcionales para un alumno.
    #[serde(
        default,
        alias = "opcionesPersonalizacion",
        alias = "personalization_options",
        alias = "personalizationOptions"
    )]
    pub opciones_personalizacion: Option<OpcionesPersonalizacion>,
}

/// Resumen de un usuario devuelto por el listado de usuarios.
#[derive(Debug, Clone, Deserialize, Serialize, ToSchema)]
pub struct GetUsersResponse {
    /// Identificador del usuario.
    pub id: String,
    /// Nombre de usuario.
    pub username: String,
    /// Rol del usuario.
    pub role: crate::auth::UserRole,
    /// Nombres de las clases a las que pertenece.
    pub classes: Vec<String>,
}

/// Filtros opcionales del listado de usuarios.
#[derive(Debug, Clone, Deserialize, IntoParams)]
#[into_params(parameter_in = Query)]
pub struct GetUsersQuery {
    /// Filtra por coincidencia parcial del nombre de usuario.
    pub username: Option<String>,
    /// Filtra por rol exacto.
    pub role: Option<crate::auth::UserRole>,
}

/// Detalle completo de un usuario.
#[serde_as]
#[derive(Debug, Clone, Deserialize, Serialize, ToSchema)]
pub struct GetUserResponse {
    /// Identificador del usuario.
    pub id: String,
    /// Nombre de usuario.
    pub username: String,
    /// Rol del usuario.
    pub role: crate::auth::UserRole,
    /// Nombres de las clases a las que pertenece.
    pub classes: Vec<String>,
    /// Foto de perfil opcional codificada en base64.
    #[serde_as(as = "Option<Base64>")]
    #[schema(value_type = Option<String>, content_encoding = "base64")]
    pub foto: Option<Vec<u8>>,
    /// Opciones de accesibilidad asociadas si el usuario es un alumno.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub opciones_accesibilidad: Option<OpcionesAccesibilidad>,
    /// Opciones de personalización asociadas si el usuario es un alumno.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub opciones_personalizacion: Option<OpcionesPersonalizacion>,
}

/// Campos opcionales para actualizar un usuario.
#[serde_as]
#[derive(Debug, Clone, Deserialize, ToSchema)]
#[serde(deny_unknown_fields)]
pub struct UpdateUserRequest {
    /// Nuevo nombre de usuario; si se omite, se conserva el actual.
    pub username: Option<String>,
    /// Nueva foto de perfil codificada en base64; si se omite, se conserva la actual.
    #[serde_as(as = "Option<Base64>")]
    #[schema(value_type = Option<String>, content_encoding = "base64")]
    pub foto: Option<Vec<u8>>,
    /// Opciones de accesibilidad opcionales para un alumno.
    #[serde(
        default,
        alias = "opcionesAccesibilidad",
        alias = "accessibility_options",
        alias = "accessibilityOptions"
    )]
    pub opciones_accesibilidad: Option<OpcionesAccesibilidad>,
    /// Opciones de personalización opcionales para un alumno.
    #[serde(
        default,
        alias = "opcionesPersonalizacion",
        alias = "personalization_options",
        alias = "personalizationOptions"
    )]
    pub opciones_personalizacion: Option<OpcionesPersonalizacion>,
}

/// Petición para cambiar la contraseña de un usuario.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ChangePasswordRequest {
    /// Contraseña actual; es obligatoria cuando el cambio lo solicita el propio usuario.
    pub current_password: Option<String>,
    /// Nueva contraseña en texto.
    pub new_password: String,
}

/// Petición para cambiar el rol de un usuario.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ChangeRoleRequest {
    /// Nuevo rol que se asignará al usuario.
    pub role: crate::auth::UserRole,
}
