//! Modelos de la API de alumnos y sus opciones.

use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

/// Opciones de accesibilidad para un alumno.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, ToSchema)]
#[serde(default)]
pub struct OpcionesAccesibilidad {
    /// Indica si el alumno tiene activado el modo de independencia.
    pub independencia: bool,
    /// Reduce los estímulos visuales y sonoros.
    pub menos_estimulos: bool,
    /// Muestra pictogramas al alumno.
    pub alumno_pictogramas: bool,
    /// Muestra texto al alumno.
    pub alumno_texto: bool,
    /// Activa el contraste alto.
    pub contraste_alto: bool,
    /// Reduce la velocidad de las transiciones.
    pub transiciones_lentas: bool,
}

#[allow(clippy::derivable_impls)]
impl Default for OpcionesAccesibilidad {
    /// Opciones por defecto con valores conservadores (independencia = false).
    fn default() -> Self {
        Self {
            independencia: false,
            menos_estimulos: false,
            alumno_pictogramas: false,
            alumno_texto: true,
            contraste_alto: false,
            transiciones_lentas: false,
        }
    }
}

/// Opciones de personalización para un alumno.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, ToSchema)]
#[serde(default)]
pub struct OpcionesPersonalizacion {
    /// Activa las animaciones de confeti.
    pub confeti: bool,
    /// Usa un tamaño de letra ampliado.
    pub tamano_letra: bool,
    /// Tema visual seleccionado.
    pub tema: Option<String>,
    /// Activa los recordatorios.
    pub recordatorio: bool,
}

/// Petición para asignar un alumno a un tutor.
#[derive(Debug, Deserialize, ToSchema)]
pub struct AssignStudentRequest {
    /// Identificador del alumno que se quiere asignar.
    pub student_id: String,
    /// Identificador del tutor al que se asigna el alumno.
    pub tutor_id: String,
}
