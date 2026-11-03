use thiserror::Error;
use tokio::net::TcpListener;

#[derive(Debug, Error)]
enum StartupError {
    #[error(transparent)]
    Dotenv(#[from] dotenvy::Error),
    #[error(transparent)]
    Database(#[from] api::db::DbError),
    #[error(transparent)]
    Build(#[from] api::BuildError),
    #[error(transparent)]
    Io(#[from] std::io::Error),
}

#[tokio::main]
async fn main() -> Result<(), StartupError> {
    #[cfg(debug_assertions)]
    if let Err(error) = dotenvy::dotenv()
        && !error.not_found()
    {
        return Err(StartupError::Dotenv(error));
    }

    // Base de datos SQLite (se crea y se siembra la primera vez).
    let connection_pool = api::db::connect().await?;
    let app = api::build_app(connection_pool).await?;

    let listener = TcpListener::bind("0.0.0.0:3000").await?;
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
