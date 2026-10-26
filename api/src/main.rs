mod auth;
mod cors;
mod db;
mod state;

use std::time::Duration;

use anyhow::{Context, Result};
use axum::{Router, routing::get};
use tokio::net::TcpListener;
use utoipa_axum::router::OpenApiRouter;
use utoipa_scalar::{Scalar, Servable};

use crate::state::AppState;

#[tokio::main]
async fn main() -> Result<()> {
    // Base de datos SQLite (se crea y se siembra la primera vez).
    let pool = db::connect().await?;

    // Sesiones opacas en SQLite.
    let sessions = auth::SesionStore::new(pool.clone());
    sessions.migrate().await?;
    sessions.clone().spawn_cleanup(Duration::from_secs(3600));

    let state = AppState { pool, sessions };

    // Rutas + documentación OpenAPI.
    let (router, mut openapi) = OpenApiRouter::<AppState>::new()
        .merge(auth::router())
        .split_for_parts();

    auth::add_security_scheme(&mut openapi);

    let app: Router = router
        .with_state(state)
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
