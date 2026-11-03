//! CORS para clientes web (Flutter Web).
//!
//! Los clientes nativos (Flutter Android/iOS/desktop) y herramientas como
//! `curl` no pasan por CORS: lo aplica el navegador. Esta capa solo sirve
//! para que un frontend web pueda leer las respuestas de la API.
//!
//! Orígenes permitidos:
//! - `CORS_ORIGINS` sin definir o vacía: cualquiera (`*`). Es seguro porque
//!   la autenticación va en `Authorization` y no hay cookies que el navegador
//!   adjunte por su cuenta.
//! - `CORS_ORIGINS="https://app.example.com,https://otro.example.com"`:
//!   solo esos orígenes.

use std::time::Duration;

use axum::http::{HeaderValue, Method, Uri, header};
use thiserror::Error;
use tower_http::cors::{AllowOrigin, CorsLayer};

/// Cuánto cachea el navegador la respuesta del preflight.
const MAX_AGE: Duration = Duration::from_secs(3600);

#[derive(Debug, Error)]
pub enum CorsError {
    #[error("origen CORS inválido en CORS_ORIGINS: {origin}")]
    InvalidOrigin { origin: String },
    #[error("origen CORS inválido en CORS_ORIGINS (falta esquema o host): {origin}")]
    MissingSchemeOrHost { origin: String },
}

/// Construye la capa CORS a partir de `CORS_ORIGINS`.
///
/// Si la variable no está definida, permite cualquier origen. Si contiene una
/// lista separada por comas, solo permite esos orígenes.
///
/// # Errores
///
/// Devuelve un error si alguno de los orígenes configurados no es una URI
/// válida con esquema y autoridad.
pub fn layer() -> Result<CorsLayer, CorsError> {
    let cors_layer = CorsLayer::new()
        .allow_methods([
            Method::GET,
            Method::POST,
            Method::PUT,
            Method::PATCH,
            Method::DELETE,
        ])
        // `Authorization` no admite el comodín `*`: hay que listarlo siempre.
        // `Content-Type` lo necesita el login (`application/json`).
        .allow_headers([header::AUTHORIZATION, header::CONTENT_TYPE])
        .max_age(MAX_AGE);

    match std::env::var("CORS_ORIGINS") {
        Ok(configuration) if !configuration.trim().is_empty() => {
            Ok(cors_layer.allow_origin(parse_origins(&configuration)?))
        }
        _ => Ok(cors_layer.allow_origin(AllowOrigin::any())),
    }
}

/// Convierte `"a, b"` en una lista de orígenes.
fn parse_origins(configuration: &str) -> Result<AllowOrigin, CorsError> {
    let origins = configuration
        .split(',')
        .map(str::trim)
        .filter(|origen| !origen.is_empty())
        .map(|origen| {
            // El navegador manda el origen sin barra final; se tolera al configurar.
            let origen = origen.strip_suffix('/').unwrap_or(origen);

            let uri: Uri = origen.parse().map_err(|_| CorsError::InvalidOrigin {
                origin: origen.to_owned(),
            })?;

            if uri.scheme().is_none() || uri.authority().is_none() {
                return Err(CorsError::MissingSchemeOrHost {
                    origin: origen.to_owned(),
                });
            }

            HeaderValue::from_str(origen).map_err(|_| CorsError::InvalidOrigin {
                origin: origen.to_owned(),
            })
        })
        .collect::<Result<Vec<_>, CorsError>>()?;

    Ok(AllowOrigin::list(origins))
}

#[cfg(test)]
/// Tests unitarios del análisis de orígenes permitidos por CORS.
mod tests {
    use super::parse_origins;

    #[test]
    /// Comprueba que se aceptan espacios y barras finales.
    fn parse_origins_accepts_trimmed_origins_and_trailing_slashes() {
        assert!(parse_origins(" https://example.com/,https://other.example.com ").is_ok());
    }

    #[test]
    /// Comprueba que se rechazan orígenes sin esquema o autoridad.
    fn parse_origins_rejects_origins_without_scheme_or_host() {
        assert!(parse_origins("example.com").is_err());
        assert!(parse_origins("https://").is_err());
    }
}
