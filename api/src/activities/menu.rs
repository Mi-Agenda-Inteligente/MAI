//! Gestión de menús entregados.

pub mod delivered;

mod access;

use utoipa_axum::router::OpenApiRouter;

use crate::AppState;

/// Construye el router de menús entregados.
pub fn router() -> OpenApiRouter<AppState> {
    delivered::router()
}
