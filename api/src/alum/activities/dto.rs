use serde::{Deserialize, Serialize};
use time::PlainDateTime;
use utoipa::ToSchema;

time::serde::format_description!(
    mod iso8601_local [time::PlainDateTime] = crate::alum::activities::date_time::ISO_FORMAT
);

#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ActivityRequest {
    #[serde(with = "iso8601_local")]
    #[schema(value_type = String, example = "2026-11-03T10:00:00")]
    pub fecha_inicio: PlainDateTime,
    #[serde(with = "iso8601_local")]
    #[schema(value_type = String, example = "2026-11-03T11:00:00")]
    pub fecha_fin: PlainDateTime,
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
    #[serde(with = "iso8601_local")]
    #[schema(value_type = String, example = "2026-11-03T10:00:00")]
    pub fecha_inicio: PlainDateTime,
    #[serde(with = "iso8601_local")]
    #[schema(value_type = String, example = "2026-11-03T11:00:00")]
    pub fecha_fin: PlainDateTime,
    pub descripcion: Option<String>,
    pub completa: bool,
    pub pictogramas: Vec<u32>,
}
