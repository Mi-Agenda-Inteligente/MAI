//! API HTTP para autenticación, sesiones y usuarios de MAI.
//!
//! La aplicación expone rutas protegidas con tokens Bearer, persiste las
//! sesiones en SQLite y genera documentación OpenAPI en `/docs`.
//!
//! El servidor se inicia con el binario del crate. Para construir la
//! aplicación en pruebas o integraciones se puede usar [`build_app`].

#![warn(missing_docs)]

pub mod activities;
pub mod alum;
pub mod auth;
pub mod classes;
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

/// Errores que pueden impedir construir la aplicación HTTP.
#[derive(Debug, Error)]
pub enum BuildError {
    /// La clave de cifrado no es válida o no está configurada.
    #[error(transparent)]
    Encryption(#[from] crypto::CryptoError),
    /// La configuración de orígenes CORS no es válida.
    #[error(transparent)]
    Cors(#[from] cors::CorsError),
    /// SQLite no pudo preparar el almacén de sesiones.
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
/// ```no_run
/// # async fn run() -> Result<(), Box<dyn std::error::Error>> {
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

/// Construye el documento OpenAPI de la API.
///
/// No necesita una conexión a la base de datos ni una clave de cifrado, así
/// que también se puede usar para exportar el esquema sin arrancar el
/// servidor.
pub fn openapi() -> utoipa::openapi::OpenApi {
    let (_, mut openapi) = api_router().split_for_parts();
    configure_openapi(&mut openapi);
    openapi
}

fn api_router() -> OpenApiRouter<AppState> {
    OpenApiRouter::<AppState>::new()
        .merge(auth::router())
        .merge(alum::handlers::router())
        .merge(activities::router())
        .merge(classes::router())
        .merge(users::handlers::router())
}

fn configure_openapi(openapi: &mut utoipa::openapi::OpenApi) {
    auth::add_security_scheme(openapi);
    openapi.info.title = "MAI API".to_owned();
    openapi.info.description =
        Some("API HTTP de MAI: autenticación, usuarios, clases, alumnos y actividades.".to_owned());
    openapi.info.version = env!("CARGO_PKG_VERSION").to_owned();
    openapi.info.contact = None;
    openapi.info.license = None;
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

    let (router, mut openapi) = api_router().split_for_parts();
    configure_openapi(&mut openapi);
    let openapi_json = openapi.clone();

    Ok(router
        .with_state(state)
        .layer(auth_layer)
        .merge(Scalar::with_url("/docs", openapi))
        .route(
            "/docs/openapi.json",
            axum::routing::get(move || {
                let openapi = openapi_json.clone();
                async move { axum::Json(openapi) }
            }),
        )
        .route("/health", axum::routing::get(|| async { "OK" }))
        .layer(cors::layer()?))
}
