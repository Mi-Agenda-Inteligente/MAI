//! Gestión de la actividad comedor: menús asignados a los alumnos y tipos de menú.

pub mod access;
pub mod dto;
pub mod handlers;
pub mod types;

use utoipa_axum::router::OpenApiRouter;

use crate::AppState;

/// Construye el router de menús de comedor y tipos de menú.
pub fn router() -> OpenApiRouter<AppState> {
    handlers::router().merge(types::router())
}
