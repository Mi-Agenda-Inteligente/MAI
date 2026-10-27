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
    let pool = db::connect().await?;

    // Sesiones gestionadas por tower-sessions y persistidas en SQLite.
    let session_store = SqliteStore::new(pool.clone());
    session_store.migrate().await?;
    let auth_layer =
        BearerTokenAuthManagerLayer::new(session_store, auth::backend::Backend::new(pool.clone()))
            .with_expiry(Some(Expiry::OnInactivity(time::Duration::hours(1))))
            .with_bearer_token_endpoint("/auth/login");

    // Rutas + documentación OpenAPI.
    let (router, mut openapi) = OpenApiRouter::<()>::new()
        .merge(auth::router())
        .split_for_parts();

    auth::add_security_scheme(&mut openapi);

    let app: Router = router
        .layer(auth_layer)
        .merge(Scalar::with_url("/scalar", openapi))
        .route("/actuator/health", get(|| async { "OK" }))
        // CORS va lo más fuera posible: también debe responder a los
        // preflight `OPTIONS` de rutas que no existen como handler.
        .layer(cors::layer()?);

    let listener = TcpListener::bind("0.0.0.0:3000")
        .await
        .context("no se pudo escuchar en el puerto 3000")?;
    println!("Servidor en http://localhost:3000");
    println!("Documentación en http://localhost:3000/scalar");
    axum::serve(listener, app).await?;

    Ok(())
}
