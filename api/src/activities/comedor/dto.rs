//! Modelos de la API de menús de comedor asignados a alumnos.

use serde::{Deserialize, Serialize};
use utoipa::{IntoParams, ToSchema};

/// Menú de un alumno.
#[derive(Debug, Clone, Serialize, ToSchema)]
pub struct StudentMenuResponse {
    /// Identificador del alumno.
    pub id_alum: String,
    /// Identificador del tipo de menú asignado al alumno, o `null` si no tiene.
    pub id_menu: Option<String>,
    /// Alias del alumno, o su nombre de usuario si no tiene alias.
    pub alias: String,
}

/// Filtro opcional para listar menús de alumnos.
#[derive(Debug, Clone, Deserialize, IntoParams)]
#[into_params(parameter_in = Query)]
pub struct StudentMenuQuery {
    /// Si se indica, solo se devuelven los alumnos pertenecientes a esa clase.
    #[serde(default)]
    pub clase: Option<i64>,
}

/// Tipo de menú que se quiere asignar a un alumno.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct AssignStudentMenuRequest {
    /// Identificador del tipo de menú.
    pub id_menu: String,
}
