//! Gestión de actividades sin asignar.

pub mod dto;
pub mod handlers;

pub use dto::{AdminActivityQuery, AdminActivityRequest, AdminActivityResponse};
pub use handlers::router;
