//! Actividades de los alumnos: DTOs y handlers HTTP.

pub mod date_time;
pub mod dto;
pub mod handlers;
pub(crate) mod support;

pub use dto::{ActivityCompletionRequest, ActivityDateQuery, ActivityRequest, ActivityResponse};
