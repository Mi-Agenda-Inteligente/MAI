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

use anyhow::{Context, Result, ensure};
use axum::http::{HeaderValue, Method, Uri, header};
use tower_http::cors::{AllowOrigin, CorsLayer};

/// Cuánto cachea el navegador la respuesta del preflight.
const MAX_AGE: Duration = Duration::from_secs(3600);

/// Construye la capa CORS a partir de `CORS_ORIGINS`.
pub fn layer() -> Result<CorsLayer> {
    let cors = CorsLayer::new()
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
        Ok(raw) if !raw.trim().is_empty() => Ok(cors.allow_origin(parse_origins(&raw)?)),
        _ => Ok(cors.allow_origin(AllowOrigin::any())),
    }
}

/// Convierte `"a, b"` en una lista de orígenes.
fn parse_origins(raw: &str) -> Result<AllowOrigin> {
    let origins = raw
        .split(',')
        .map(str::trim)
        .filter(|origin| !origin.is_empty())
        .map(|origin| {
            // El navegador manda el origen sin barra final; se tolera al configurar.
            let origin = origin.strip_suffix('/').unwrap_or(origin);

            let uri: Uri = origin
                .parse()
                .with_context(|| format!("origen CORS inválido en CORS_ORIGINS: {origin}"))?;

            ensure!(
                uri.scheme().is_some() && uri.authority().is_some(),
                "origen CORS inválido en CORS_ORIGINS (falta esquema o host): {origin}"
            );

            HeaderValue::from_str(origin)
                .with_context(|| format!("origen CORS inválido en CORS_ORIGINS: {origin}"))
        })
        .collect::<Result<Vec<_>>>()?;

    Ok(AllowOrigin::list(origins))
}
