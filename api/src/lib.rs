//! API HTTP para autenticación, sesiones y usuarios de MAI.
//!
//! La aplicación expone rutas protegidas con tokens Bearer, persiste las
//! sesiones en SQLite y genera documentación OpenAPI en `/docs`.
//!
//! El servidor se inicia con el binario del crate. Para construir la
//! aplicación en pruebas o integraciones se puede usar [`build_app`].

pub mod alum;
pub mod auth;
mod cors;
pub mod crypto;
pub mod db;
pub mod startup;
pub mod users;

use axum::Router;
use axum_login::tower_sessions::Expiry;
use axum_login_bearer::BearerTokenAuthManagerLayer;
use sqlx::SqlitePool;
use thiserror::Error;
use tower_sessions_sqlx_store::SqliteStore;
use utoipa_axum::router::OpenApiRouter;
use utoipa_scalar::{Scalar, Servable};

/// Estado compartido por los handlers de la aplicación.
#[derive(Clone)]
pub struct AppState {
    /// Pool de conexiones SQLite usado por los módulos de la API.
    pub pool: SqlitePool,
    /// Clave para cifrar datos sensibles antes de persistirlos.
    pub encryption_key: crypto::EncryptionKey,
}

#[derive(Debug, Error)]
pub enum BuildError {
    #[error(transparent)]
    Encryption(#[from] crypto::CryptoError),
    #[error(transparent)]
    Cors(#[from] cors::CorsError),
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
}

/// Construye la aplicación HTTP con el pool de base de datos indicado.
///
/// La aplicación incluye las rutas de autenticación, `/health`, `/docs`, la
/// capa CORS y la persistencia de sesiones. Configura una expiración por
/// inactividad de una hora.
///
/// # Errores
///
/// Devuelve un error si no se puede crear la tabla de sesiones o si la
/// configuración CORS es inválida.
///
/// # Ejemplos
///
/// En el arranque de un servidor, se abre el pool, se construye el router y
/// finalmente se entrega a `axum::serve`:
///
/// ```text
/// # async fn run() -> anyhow::Result<()> {
/// use tokio::net::TcpListener;
///
/// let pool = api::db::connect().await?;
/// let app = api::build_app(pool).await?;
/// let listener = TcpListener::bind("0.0.0.0:3000").await?;
/// axum::serve(listener, app).await?;
/// # Ok(())
/// # }
/// ```
pub async fn build_app(connection_pool: SqlitePool) -> Result<Router, BuildError> {
    build_app_with_key(connection_pool, crypto::EncryptionKey::from_env()?).await
}

/// Construye la aplicación con una clave de cifrado explícita.
pub async fn build_app_with_key(
    connection_pool: SqlitePool,
    encryption_key: crypto::EncryptionKey,
) -> Result<Router, BuildError> {
    let state = AppState {
        pool: connection_pool.clone(),
        encryption_key,
    };
    let session_store = SqliteStore::new(connection_pool.clone());
    session_store.migrate().await?;
    let auth_layer = BearerTokenAuthManagerLayer::new(
        session_store,
        auth::backend::Backend::new(connection_pool.clone()),
    )
    .with_expiry(Some(Expiry::OnInactivity(time::Duration::hours(1))))
    .with_bearer_token_endpoint("/auth/login");

    let (router, mut openapi) = OpenApiRouter::<AppState>::new()
        .merge(auth::router())
        .merge(alum::handlers::router())
        .merge(users::handlers::router())
        .split_for_parts();

    auth::add_security_scheme(&mut openapi);

    Ok(router
        .with_state(state)
        .layer(auth_layer)
        .merge(Scalar::with_url("/docs", openapi))
        .route("/health", axum::routing::get(|| async { "OK" }))
        .layer(cors::layer()?))
}
