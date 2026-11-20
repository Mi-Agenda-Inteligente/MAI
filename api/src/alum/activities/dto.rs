use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ActivityRequest {
    pub fecha: String,
    pub hora_inicio: String,
    pub hora_final: String,
    pub descripcion: Option<String>,
    #[serde(default)]
    pub pictogramas: Vec<u32>,
}

/// Estado de compleción que se quiere asignar a una actividad.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ActivityCompletionRequest {
    pub completa: bool,
}

#[derive(Debug, Clone, Serialize, ToSchema)]
pub struct ActivityResponse {
    pub id: i64,
    pub fecha: String,
    pub hora_inicio: String,
    pub hora_final: String,
    pub descripcion: Option<String>,
    pub completa: bool,
    pub pictogramas: Vec<u32>,
}
