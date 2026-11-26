//! Formato ISO 8601 usado por las fechas de las actividades.
//!
//! Las fechas de una actividad son fechas y horas locales, sin zona horaria.
//! Se serializan como `AAAA-MM-DDTHH:MM:SS` y se validan con el formateador
//! ISO 8601 que proporciona `time`.

use time::{
    PlainDateTime,
    format_description::well_known::{Iso8601, iso8601},
};

/// Configuración ISO 8601 con fecha y hora, sin zona horaria ni fracciones.
const ISO_CONFIG: iso8601::EncodedConfig = iso8601::Config::DEFAULT
    .set_formatted_components(iso8601::FormattedComponents::DateTime)
    .set_time_precision(iso8601::TimePrecision::Second {
        decimal_digits: None,
    })
    .encode();

/// Formato ISO 8601 para una fecha y hora locales.
pub const ISO_FORMAT: Iso8601<ISO_CONFIG> = Iso8601::<ISO_CONFIG>;

/// Convierte una fecha y hora en su representación ISO 8601.
pub fn to_iso(value: PlainDateTime) -> String {
    value
        .format(&ISO_FORMAT)
        .expect("el formato ISO 8601 solo necesita componentes de fecha y hora")
}

/// Interpreta una fecha y hora en formato ISO 8601.
pub fn from_iso(value: &str) -> Result<PlainDateTime, time::error::Parse> {
    PlainDateTime::parse(value, &ISO_FORMAT)
}
