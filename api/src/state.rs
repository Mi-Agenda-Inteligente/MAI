//! Estado compartido de la aplicación.

use axum::extract::FromRef;
use sqlx::SqlitePool;

use crate::auth::SesionStore;

/// Estado que reciben los handlers.
#[derive(Clone)]
pub struct AppState {
    pub pool: SqlitePool,
    pub sessions: SesionStore,
}

/// Permite que el extractor `CurrentUser` obtenga el almacén de sesiones.
impl FromRef<AppState> for SesionStore {
    fn from_ref(state: &AppState) -> Self {
        state.sessions.clone()
    }
}
