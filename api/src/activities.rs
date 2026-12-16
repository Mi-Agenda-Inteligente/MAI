//! Gestión de actividades sin asignar.

pub mod comedor;
pub mod dto;
pub mod handlers;
pub mod menu;
pub mod planb;
pub mod types;

use utoipa_axum::router::OpenApiRouter;

use crate::AppState;

pub use dto::{AdminActivityQuery, AdminActivityRequest, AdminActivityResponse};
pub use planb::{PlanBRequest, PlanBResponse};

pub fn router() -> OpenApiRouter<AppState> {
    handlers::router()
        .merge(comedor::router())
        .merge(menu::router())
        .merge(planb::router())
        .merge(types::router())
}
