//! Gestión de menús entregados.

pub mod delivered;

mod access;

use utoipa_axum::router::OpenApiRouter;

use crate::AppState;

pub fn router() -> OpenApiRouter<AppState> {
    delivered::router()
}
