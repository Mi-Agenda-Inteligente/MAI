//! Autenticación basada en sesión con `axum-login` y SQLite.
//!
//! - [`model`]: usuario, credenciales y DTOs.
//! - [`backend`]: implementación de `AuthnBackend` sobre la tabla `Tutor`.
//! - [`handlers`]: endpoints `/auth/login`, `/auth/logout` y `/auth/me`.
//! - [`password`]: hash y verificación con argon2.

pub mod backend;
pub mod handlers;
pub mod model;
pub mod password;

use std::time::Duration as StdDuration;

use axum_login::{
    AuthManagerLayerBuilder,
    tower_sessions::{ExpiredDeletion, Expiry, SessionManagerLayer, cookie::SameSite},
};
use sqlx::SqlitePool;
use time::Duration;
use tower_sessions_sqlx_store::SqliteStore;
use utoipa::openapi::security::{ApiKey, ApiKeyValue, SecurityScheme};
use utoipa_axum::router::OpenApiRouter;

pub use backend::Backend;

/// Tiempo de inactividad tras el cual la sesión caduca.
const SESSION_INACTIVITY: Duration = Duration::hours(1);

/// Construye el router de autenticación con la capa de sesiones en SQLite.
pub async fn router(backend: Backend, pool: SqlitePool) -> Result<OpenApiRouter, sqlx::Error> {
    let session_store = SqliteStore::new(pool);
    session_store.migrate().await?;

    // Limpieza periódica de sesiones caducadas.
    let _cleanup = tokio::spawn(
        session_store
            .clone()
            .continuously_delete_expired(StdDuration::from_secs(3600)),
    );

    let session_layer = SessionManagerLayer::new(session_store)
        .with_name("session")
        // En producción debe ser `true` y servir la API por HTTPS.
        .with_secure(false)
        .with_same_site(SameSite::Lax)
        // Caducidad deslizante: 1 h desde el último uso.
        .with_expiry(Expiry::OnInactivity(SESSION_INACTIVITY))
        // Sin esto la caducidad solo se renueva cuando cambia la sesión
        // (es decir, al hacer login), no en cada petición.
        .with_always_save(true);

    let auth_layer = AuthManagerLayerBuilder::new(backend, session_layer).build();

    Ok(handlers::router().layer(auth_layer))
}

/// Registra el esquema de seguridad de cookie en la documentación OpenAPI.
pub fn add_security_scheme(api: &mut utoipa::openapi::OpenApi) {
    let components = api.components.get_or_insert_with(Default::default);
    components.add_security_scheme(
        "session_auth",
        SecurityScheme::ApiKey(ApiKey::Cookie(ApiKeyValue::new("session"))),
    );
}
