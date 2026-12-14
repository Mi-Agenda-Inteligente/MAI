//! Utilidades compartidas por los handlers de actividades.

use axum::http::StatusCode;

use crate::db::activity::ActivityDbError;

/// Resuelve el tipo de una actividad nueva.
///
/// Los administradores pueden elegir el tipo; el resto de usuarios siempre
/// crea actividades de tipo `personal`.
pub(crate) fn resolve_create_type(
    tipo: Option<String>,
    is_admin: bool,
) -> Result<Option<String>, StatusCode> {
    if !is_admin {
        return Ok(Some("personal".to_owned()));
    }
    let tipo = normalize_type(tipo)?;
    Ok(Some(tipo.unwrap_or_else(|| "personal".to_owned())))
}

/// Resuelve el tipo al actualizar una actividad.
///
/// Solo los administradores pueden cambiarlo. Si no se envía un tipo nuevo, se
/// conserva el que ya tenía la actividad.
pub(crate) fn resolve_update_type(
    tipo: Option<String>,
    is_admin: bool,
) -> Result<Option<String>, StatusCode> {
    if !is_admin {
        return Ok(None);
    }
    normalize_type(tipo)
}

fn normalize_type(tipo: Option<String>) -> Result<Option<String>, StatusCode> {
    match tipo {
        Some(tipo) => {
            let tipo = tipo.trim();
            if tipo.is_empty() {
                Err(StatusCode::BAD_REQUEST)
            } else {
                Ok(Some(tipo.to_owned()))
            }
        }
        None => Ok(None),
    }
}

/// Traduce los errores del repositorio de actividades a códigos HTTP.
pub(crate) fn map_activity_error(error: ActivityDbError) -> StatusCode {
    match error {
        ActivityDbError::ActivityTypeNotFound | ActivityDbError::PlanBNotFound => {
            StatusCode::UNPROCESSABLE_ENTITY
        }
        ActivityDbError::StudentNotFound
        | ActivityDbError::ClassNotFound
        | ActivityDbError::ActivityNotFound => StatusCode::NOT_FOUND,
        ActivityDbError::Database(_) | ActivityDbError::InvalidDateTime(_) => {
            StatusCode::INTERNAL_SERVER_ERROR
        }
    }
}
