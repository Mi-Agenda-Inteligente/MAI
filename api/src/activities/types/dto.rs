//! Modelos de la API de tipos de actividad.

use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

/// Tipo de actividad almacenado en la base de datos.
#[derive(Debug, Clone, Deserialize, Serialize, ToSchema)]
pub struct ActivityTypeResponse {
    /// Identificador textual del tipo de actividad.
    pub id: String,
}

/// Tipo de actividad que se quiere crear o actualizar.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ActivityTypeRequest {
    /// Identificador textual del tipo de actividad.
    pub id: String,
}
