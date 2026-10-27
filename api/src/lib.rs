pub mod auth;
mod cors;
pub mod db;

use anyhow::Result;
use axum::Router;
use axum_login::tower_sessions::Expiry;
use axum_login_bearer::BearerTokenAuthManagerLayer;
use sqlx::SqlitePool;
use tower_sessions_sqlx_store::SqliteStore;
use utoipa_axum::router::OpenApiRouter;
use utoipa_scalar::{Scalar, Servable};

/// Construye la aplicación HTTP con el pool de base de datos indicado.
pub async fn build_app(connection_pool: SqlitePool) -> Result<Router> {
    let session_store = SqliteStore::new(connection_pool.clone());
    session_store.migrate().await?;
    let auth_layer = BearerTokenAuthManagerLayer::new(
        session_store,
        auth::backend::Backend::new(connection_pool),
    )
    .with_expiry(Some(Expiry::OnInactivity(time::Duration::hours(1))))
    .with_bearer_token_endpoint("/auth/login");

    let (router, mut openapi) = OpenApiRouter::<()>::new()
        .merge(auth::router())
        .split_for_parts();

    auth::add_security_scheme(&mut openapi);

    Ok(router
        .layer(auth_layer)
        .merge(Scalar::with_url("/docs", openapi))
        .route("/health", axum::routing::get(|| async { "OK" }))
        .layer(cors::layer()?))
}
// prueba
