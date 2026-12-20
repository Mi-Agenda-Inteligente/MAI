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

#[cfg(test)]
mod tests {
    use super::*;
    use time::macros::datetime;

    #[test]
    fn formats_dates_without_timezone_or_fractional_seconds() {
        let value = datetime!(2026-11-03 10:15:30);

        assert_eq!(to_iso(value), "2026-11-03T10:15:30");
    }

    #[test]
    fn round_trips_valid_date_times() {
        for value in [
            datetime!(2026-11-03 10:00:00),
            datetime!(2024-02-29 23:59:59),
            datetime!(2026-01-01 00:00:00),
        ] {
            let parsed = from_iso(&to_iso(value)).expect("valid ISO date");
            assert_eq!(parsed, value);
        }
    }

    #[test]
    fn rejects_malformed_or_non_local_date_times() {
        for value in [
            "",
            "2026-11-03",
            "2026-11-03 10:00:00",
            "03/11/2026 10:00:00",
            "2026-13-03T10:00:00",
            "2026-11-03T25:00:00",
        ] {
            assert!(from_iso(value).is_err(), "expected error for {value:?}");
        }
    }
}
