use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ActivityRequest {
    pub fecha: String,
    pub hora_inicio: String,
    pub hora_final: String,
    pub descripcion: Option<String>,
    /// Estado de compleción de la actividad.
    ///
    /// En la creación vale `false` si no se indica. En la actualización se
    /// conserva el valor actual si no se envía.
    #[serde(default)]
    pub completa: Option<bool>,
}

#[derive(Debug, Clone, Serialize, ToSchema)]
pub struct ActivityResponse {
    pub id: i64,
    pub fecha: String,
    pub hora_inicio: String,
    pub hora_final: String,
    pub descripcion: Option<String>,
    pub completa: bool,
}
