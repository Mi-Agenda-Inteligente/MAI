//! Autenticación con `axum-login`, `tower-sessions` y usuarios en SQLite.
//!
//! - [`entity`]: entidades persistidas en la base de datos.
//! - [`dto`]: modelos de entrada y salida de la API.
//! - [`repository`]: consultas a las tablas de la base de datos.
//! - [`password`]: hash y verificación con argon2.
//! - [`backend`]: integración de usuarios con `axum-login`.
//! - [`handlers`]: endpoints `/auth/login`, `/auth/logout` y `/auth/me`.

pub mod backend;
pub mod dto;
pub mod entity;
pub mod handlers;
pub mod password;
pub mod repository;

pub use entity::UserRole;
use utoipa::openapi::security::{HttpAuthScheme, HttpBuilder, SecurityScheme};
use utoipa_axum::router::OpenApiRouter;

/// Router con las rutas de autenticación.
///
/// # Ejemplos
///
/// El router de autenticación se combina con el resto de rutas antes de
/// aplicar las capas comunes de la aplicación:
///
/// ```
/// use utoipa_axum::router::OpenApiRouter;
///
/// let app = OpenApiRouter::<()>::new()
///     .merge(api::auth::router());
/// let _app = app;
/// ```
pub fn router() -> OpenApiRouter<()> {
    handlers::router()
}

/// Registra el esquema de seguridad en la documentación OpenAPI.
///
/// Esta función modifica el documento OpenAPI recibido y registra el esquema
/// Bearer opaco con el nombre `bearerAuth`.
pub fn add_security_scheme(openapi: &mut utoipa::openapi::OpenApi) {
    let components = openapi.components.get_or_insert_with(Default::default);
    components.add_security_scheme(
        "bearerAuth",
        SecurityScheme::Http(
            HttpBuilder::new()
                .scheme(HttpAuthScheme::Bearer)
                .bearer_format("opaque")
                .build(),
        ),
    );
}
