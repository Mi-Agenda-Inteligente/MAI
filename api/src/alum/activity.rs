use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ActivityRequest {
    pub fecha: String,
    pub hora_inicio: String,
    pub hora_final: String,
    pub descripcion: Option<String>,
}

#[derive(Debug, Clone, Serialize, ToSchema)]
pub struct ActivityResponse {
    pub id: i64,
    pub fecha: String,
    pub hora_inicio: String,
    pub hora_final: String,
    pub descripcion: Option<String>,
}
