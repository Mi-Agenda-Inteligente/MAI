//! Modelos de la API de clases.

use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

/// Clase devuelta por la API.
#[derive(Debug, Clone, Deserialize, Serialize, ToSchema)]
pub struct ClassResponse {
    /// Identificador interno de la clase.
    pub id: i64,
    /// Nombre visible de la clase.
    pub nombre: String,
}

/// Miembro (alumno o profesor) de una clase.
#[derive(Debug, Clone, Deserialize, Serialize, ToSchema)]
pub struct ClassMemberResponse {
    /// Identificador del usuario miembro de la clase.
    pub id: String,
    /// Nombre de usuario del miembro.
    pub username: String,
}

/// Datos para crear o renombrar una clase.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ClassRequest {
    /// Nombre de la clase.
    pub nombre: String,
}
