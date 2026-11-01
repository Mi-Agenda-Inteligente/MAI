use anyhow::{Context, Result};
use tokio::net::TcpListener;

#[tokio::main]
async fn main() -> Result<()> {
    #[cfg(debug_assertions)]
    if let Err(error) = dotenvy::dotenv()
        && !error.not_found()
    {
        return Err(error).context("no se pudo cargar el archivo .env");
    }

    // Base de datos SQLite (se crea y se siembra la primera vez).
    let connection_pool = api::db::connect().await?;
    let app = api::build_app(connection_pool).await?;

    let listener = TcpListener::bind("0.0.0.0:3000")
        .await
        .context("no se pudo escuchar en el puerto 3000")?;
    println!("Servidor en http://localhost:3000");
    println!("Documentación en http://localhost:3000/docs");
    println!(
        "Documentación en http://{}:3000/docs",
        local_ip_address::local_ip().unwrap()
    );
    axum::serve(listener, app).await?;

    Ok(())
}
// prueba
