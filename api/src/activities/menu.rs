//! Gestión de menús.

pub mod students;
pub mod types;

use utoipa_axum::router::OpenApiRouter;

use crate::AppState;

pub fn router() -> OpenApiRouter<AppState> {
    types::router().merge(students::router())
}
