//! Modelos de la API de actividades sin asignar.

use serde::{Deserialize, Serialize};
use time::PlainDateTime;
use utoipa::{IntoParams, ToSchema};

time::serde::format_description!(
    mod iso8601_local [time::PlainDateTime] = crate::alum::activities::date_time::ISO_FORMAT
);

/// Actividad que un administrador quiere crear sin asignarla a nadie.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct AdminActivityRequest {
    /// Identificador del tipo de actividad.
    pub tipo: String,
    /// Fecha y hora de inicio en formato ISO local.
    #[serde(with = "iso8601_local")]
    #[schema(value_type = String, example = "2026-11-03T10:00:00")]
    pub fecha_inicio: PlainDateTime,
    /// Fecha y hora de fin en formato ISO local.
    #[serde(with = "iso8601_local")]
    #[schema(value_type = String, example = "2026-11-03T11:00:00")]
    pub fecha_fin: PlainDateTime,
    /// Descripción opcional de la actividad.
    pub descripcion: Option<String>,
    /// Plan B opcional asociado a la actividad.
    #[serde(default)]
    pub planb_id: Option<i64>,
    /// Pictogramas que componen la actividad, en orden.
    #[serde(default)]
    pub pictogramas: Vec<u32>,
}

/// Actividad sin asignar devuelta por la API de administración.
#[derive(Debug, Clone, Serialize, ToSchema)]
pub struct AdminActivityResponse {
    /// Identificador interno de la actividad.
    pub id: i64,
    /// Tipo de actividad, si está definido.
    pub tipo: Option<String>,
    /// Fecha y hora de inicio en formato ISO local.
    #[serde(with = "iso8601_local")]
    #[schema(value_type = String, example = "2026-11-03T10:00:00")]
    pub fecha_inicio: PlainDateTime,
    /// Fecha y hora de fin en formato ISO local.
    #[serde(with = "iso8601_local")]
    #[schema(value_type = String, example = "2026-11-03T11:00:00")]
    pub fecha_fin: PlainDateTime,
    /// Descripción opcional de la actividad.
    pub descripcion: Option<String>,
    /// Plan B asociado a la actividad, si tiene uno.
    pub planb_id: Option<i64>,
    /// Pictogramas que componen la actividad, en orden.
    pub pictogramas: Vec<u32>,
}

/// Filtro opcional para listar actividades por tipo.
#[derive(Debug, Clone, Deserialize, IntoParams)]
#[into_params(parameter_in = Query)]
pub struct AdminActivityQuery {
    /// Solo se devuelven actividades del tipo indicado.
    pub tipo: Option<String>,
}
