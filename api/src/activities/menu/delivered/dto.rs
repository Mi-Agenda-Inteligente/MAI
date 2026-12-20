//! Modelos de la API de menús entregados.

use serde::{Deserialize, Serialize};
use utoipa::{IntoParams, ToSchema};

/// Estado de entrega del menú de un alumno.
#[derive(Debug, Clone, Serialize, ToSchema)]
pub struct StudentDeliveredMenuResponse {
    /// Identificador del alumno.
    pub id_alum: String,
    /// Indica si el menú se ha entregado al alumno, o `null` si no hay registro.
    pub entregado: Option<bool>,
    /// Alias del alumno, o su nombre de usuario si no tiene alias.
    pub alias: String,
}

/// Filtro opcional para listar menús entregados.
#[derive(Debug, Clone, Deserialize, IntoParams)]
#[into_params(parameter_in = Query)]
pub struct DeliveredMenuQuery {
    /// Si se indica, solo se devuelven los alumnos pertenecientes a esa clase.
    #[serde(default)]
    pub clase: Option<i64>,
}

/// Estado de entrega que se quiere guardar para un alumno.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct SetDeliveredMenuRequest {
    /// Indica si el menú está entregado.
    pub entregado: bool,
}
