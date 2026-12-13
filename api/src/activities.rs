//! Gestión de actividades sin asignar.

pub mod dto;
pub mod handlers;
pub mod types;

use utoipa_axum::router::OpenApiRouter;

use crate::AppState;

pub use dto::{AdminActivityQuery, AdminActivityRequest, AdminActivityResponse};

pub fn router() -> OpenApiRouter<AppState> {
    handlers::router().merge(types::router())
}
