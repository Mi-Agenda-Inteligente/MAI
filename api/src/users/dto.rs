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

#[derive(Debug, Clone, Deserialize, Serialize, ToSchema)]
pub struct GetUsersResponse {
    pub id: String,
    pub username: String,
    pub role: crate::auth::UserRole,
    pub class: Option<String>,
}

#[derive(Debug, Clone, Deserialize, IntoParams)]
#[into_params(parameter_in = Query)]
pub struct GetUsersQuery {
    /// Filtra por coincidencia parcial del nombre de usuario.
    pub username: Option<String>,
    /// Filtra por rol exacto.
    pub role: Option<crate::auth::UserRole>,
}

#[serde_as]
#[derive(Debug, Clone, Deserialize, Serialize, ToSchema)]
pub struct GetUserResponse {
    pub id: String,
    pub username: String,
    pub role: crate::auth::UserRole,
    pub class: Option<String>,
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

#[serde_as]
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct UpdateUserRequest {
    pub username: Option<String>,
    pub class: Option<String>,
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

#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ChangePasswordRequest {
    pub current_password: Option<String>,
    pub new_password: String,
}

#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ChangeRoleRequest {
    pub role: crate::auth::UserRole,
}
