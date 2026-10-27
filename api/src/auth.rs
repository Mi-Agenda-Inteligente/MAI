//! Autenticación con `axum-login`, `tower-sessions` y usuarios en SQLite.
//!
//! - [`model`]: usuarios, credenciales y DTOs.
//! - [`repository`]: consultas a la tabla `Tutor`.
//! - [`password`]: hash y verificación con argon2.
//! - [`backend`]: integración de usuarios con `axum-login`.
//! - [`handlers`]: endpoints `/auth/login`, `/auth/logout` y `/auth/me`.

pub mod backend;
pub mod handlers;
pub mod model;
pub mod password;
pub mod repository;

pub use repository::UserRole;
use utoipa::openapi::security::{HttpAuthScheme, HttpBuilder, SecurityScheme};
use utoipa_axum::router::OpenApiRouter;

/// Router con las rutas de autenticación.
pub fn router() -> OpenApiRouter<()> {
    handlers::router()
}

/// Registra el esquema de seguridad en la documentación OpenAPI.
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
