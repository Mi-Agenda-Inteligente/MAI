use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

/// Opciones de accesibilidad para un alumno.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, ToSchema)]
#[serde(default)]
pub struct OpcionesAccesibilidad {
    /// Indica si el alumno tiene activado el modo de independencia.
    pub independencia: bool,
}

#[allow(clippy::derivable_impls)]
impl Default for OpcionesAccesibilidad {
    /// Opciones por defecto con valores conservadores (independencia = false).
    fn default() -> Self {
        Self {
            independencia: false,
        }
    }
}

#[derive(Debug, Deserialize, ToSchema)]
pub struct AssignStudentRequest {
    pub student_id: String,
    pub tutor_id: String,
}
