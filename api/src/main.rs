#![allow(non_snake_case)]

mod auth;
mod cors;
mod db;

use anyhow::{Context, Result};
use axum::{Router, routing::get};
use axum_login::tower_sessions::Expiry;
use axum_login_bearer::BearerTokenAuthManagerLayer;
use tokio::net::TcpListener;
use tower_sessions_sqlx_store::SqliteStore;
use utoipa_axum::router::OpenApiRouter;
use utoipa_scalar::{Scalar, Servable};

#[tokio::main]
async fn main() -> Result<()> {
    // Base de datos SQLite (se crea y se siembra la primera vez).
    let connectionPool = db::connect().await?;

    // Sesiones gestionadas por tower-sessions y persistidas en SQLite.
    let sessionStore = SqliteStore::new(connectionPool.clone());
    sessionStore.migrate().await?;
    let authLayer = BearerTokenAuthManagerLayer::new(
        sessionStore,
        auth::backend::Backend::new(connectionPool.clone()),
    )
    .with_expiry(Some(Expiry::OnInactivity(time::Duration::hours(1))))
    .with_bearer_token_endpoint("/auth/login");

    // Rutas y documentación OpenAPI.
    let (router, mut openapi) = OpenApiRouter::<()>::new()
        .merge(auth::router())
        .split_for_parts();

    auth::addSecurityScheme(&mut openapi);

    let app: Router = router
        .layer(authLayer)
        .merge(Scalar::with_url("/docs", openapi))
        .route("/health", get(|| async { "OK" }))
        // CORS va lo más fuera posible para responder también a los
        // preflight `OPTIONS` de rutas que no tienen handler.
        .layer(cors::layer()?);

    let listener = TcpListener::bind("0.0.0.0:3000")
        .await
        .context("no se pudo escuchar en el puerto 3000")?;
    println!("Servidor en http://localhost:3000");
    println!("Documentación en http://localhost:3000/docs");
    axum::serve(listener, app).await?;

    Ok(())
}
