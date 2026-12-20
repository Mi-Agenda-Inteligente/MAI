//! Modelos de la API de tipos de menú.

use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

/// Tipo de menú almacenado en la base de datos.
#[derive(Debug, Clone, Deserialize, Serialize, ToSchema)]
pub struct MenuTypeResponse {
    /// Identificador textual del tipo de menú.
    pub id: String,
}

/// Tipo de menú que se quiere crear o actualizar.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct MenuTypeRequest {
    /// Identificador textual del tipo de menú.
    pub id: String,
}
