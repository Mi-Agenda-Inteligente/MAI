//! Autenticación con sesiones opacas y usuarios en SQLite.
//!
//! - [`model`]: usuario, credenciales y DTOs.
//! - [`repository`]: consultas a la tabla `Tutor`.
//! - [`password`]: hash y verificación con argon2.
//! - [`session`]: almacén de sesiones sobre la tabla `Sesion`.
//! - [`extract`]: extractor [`CurrentUser`].
//! - [`handlers`]: endpoints `/auth/login`, `/auth/logout` y `/auth/me`.

pub mod extract;
pub mod handlers;
pub mod model;
pub mod password;
pub mod repository;
pub mod session;

pub use session::SesionStore;

use utoipa::openapi::security::{HttpAuthScheme, HttpBuilder, SecurityScheme};
use utoipa_axum::router::OpenApiRouter;

use crate::state::AppState;

/// Router con las rutas de autenticación.
pub fn router() -> OpenApiRouter<AppState> {
    handlers::router()
}

/// Registra el esquema de seguridad Bearer en la documentación OpenAPI.
pub fn add_security_scheme(api: &mut utoipa::openapi::OpenApi) {
    let components = api.components.get_or_insert_with(Default::default);
    components.add_security_scheme(
        "bearer_auth",
        SecurityScheme::Http(
            HttpBuilder::new()
                .scheme(HttpAuthScheme::Bearer)
                .bearer_format("opaque")
                .build(),
        ),
    );
}
