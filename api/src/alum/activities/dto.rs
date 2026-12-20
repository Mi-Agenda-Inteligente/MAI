//! Modelos de la API de actividades de los alumnos.

use serde::{Deserialize, Serialize};
use time::PlainDateTime;
use utoipa::{IntoParams, ToSchema};

time::serde::format_description!(
    mod iso8601_local [time::PlainDateTime] = crate::alum::activities::date_time::ISO_FORMAT
);

/// Datos para crear o actualizar una actividad de un alumno.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ActivityRequest {
    /// Tipo de actividad. Solo los administradores pueden elegirlo; para el
    /// resto de usuarios las actividades nuevas son siempre de tipo
    /// `personal`.
    #[serde(default)]
    pub tipo: Option<String>,
    /// Fecha y hora de inicio en formato ISO local (`AAAA-MM-DDTHH:MM:SS`).
    #[serde(with = "iso8601_local")]
    #[schema(value_type = String, example = "2026-11-03T10:00:00")]
    pub fecha_inicio: PlainDateTime,
    /// Fecha y hora de fin en formato ISO local (`AAAA-MM-DDTHH:MM:SS`).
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

/// Filtro opcional por rango de fechas para listar actividades.
///
/// Los límites son inclusivos. Si no se indica uno de ellos, no se aplica esa
/// comprobación.
#[derive(Debug, Clone, Deserialize, IntoParams)]
#[into_params(parameter_in = Query)]
#[serde(rename_all = "camelCase")]
pub struct ActivityDateQuery {
    /// Solo se devuelven actividades cuya fecha de inicio sea igual o posterior.
    #[serde(default, with = "iso8601_local::option")]
    #[param(value_type = String, example = "2026-11-03T10:00:00")]
    pub fecha_inicio: Option<PlainDateTime>,
    /// Solo se devuelven actividades cuya fecha de fin sea igual o anterior.
    #[serde(default, with = "iso8601_local::option")]
    #[param(value_type = String, example = "2026-11-03T11:00:00")]
    pub fecha_fin: Option<PlainDateTime>,
}

/// Estado de compleción que se quiere asignar a una actividad.
#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ActivityCompletionRequest {
    /// Indica si la actividad debe marcarse como completada.
    pub completa: bool,
}

/// Actividad devuelta por la API para un alumno o una clase.
#[derive(Debug, Clone, Serialize, ToSchema)]
pub struct ActivityResponse {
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
    /// Indica si el alumno ha completado la actividad.
    pub completa: bool,
    /// Pictogramas que componen la actividad, en orden.
    pub pictogramas: Vec<u32>,
}
