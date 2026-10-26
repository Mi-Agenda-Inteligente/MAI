mod auth;
mod db;

use anyhow::{Context, Result};
use axum::{Router, routing::get};
use tokio::net::TcpListener;
use utoipa_axum::router::OpenApiRouter;
use utoipa_scalar::{Scalar, Servable};

#[tokio::main]
async fn main() -> Result<()> {
    // Base de datos SQLite (se crea y se siembra la primera vez).
    let pool = db::connect().await?;
    let backend = auth::Backend::new(pool.clone());

    // Rutas + documentación OpenAPI.
    let (router, mut openapi) = OpenApiRouter::new()
        .merge(
            auth::router(backend, pool)
                .await
                .context("no se pudo inicializar el almacén de sesiones")?,
        )
        .split_for_parts();

    auth::add_security_scheme(&mut openapi);

    let app: Router = router
        .merge(Scalar::with_url("/scalar", openapi))
        .route("/actuator/health", get(|| async { "OK" }));

    let listener = TcpListener::bind("0.0.0.0:3000")
        .await
        .context("no se pudo escuchar en el puerto 3000")?;
    println!("Servidor en http://localhost:3000");
    println!("Documentación en http://localhost:3000/scalar");
    axum::serve(listener, app).await?;

    Ok(())
}
