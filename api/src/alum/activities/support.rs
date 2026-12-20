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

#[cfg(test)]
mod tests {
    use super::*;
    use crate::alum::activities::date_time;

    #[test]
    fn create_type_defaults_to_personal_for_admins_and_is_trimmed() {
        assert_eq!(
            resolve_create_type(None, true),
            Ok(Some("personal".to_owned()))
        );
        assert_eq!(
            resolve_create_type(Some("  menu  ".to_owned()), true),
            Ok(Some("menu".to_owned()))
        );
    }

    #[test]
    fn non_admins_always_create_personal_activities() {
        assert_eq!(
            resolve_create_type(Some("menu".to_owned()), false),
            Ok(Some("personal".to_owned()))
        );
        assert_eq!(
            resolve_create_type(None, false),
            Ok(Some("personal".to_owned()))
        );
    }

    #[test]
    fn admin_create_rejects_blank_types() {
        assert_eq!(
            resolve_create_type(Some("   ".to_owned()), true),
            Err(StatusCode::BAD_REQUEST)
        );
    }

    #[test]
    fn update_type_is_only_applied_for_admins() {
        assert_eq!(
            resolve_update_type(Some("menu".to_owned()), false),
            Ok(None)
        );
        assert_eq!(resolve_update_type(None, false), Ok(None));

        assert_eq!(resolve_update_type(None, true), Ok(None));
        assert_eq!(
            resolve_update_type(Some("  comedor ".to_owned()), true),
            Ok(Some("comedor".to_owned()))
        );
        assert_eq!(
            resolve_update_type(Some(" ".to_owned()), true),
            Err(StatusCode::BAD_REQUEST)
        );
    }

    #[test]
    fn maps_activity_errors_to_http_status_codes() {
        assert_eq!(
            map_activity_error(ActivityDbError::ActivityTypeNotFound),
            StatusCode::UNPROCESSABLE_ENTITY
        );
        assert_eq!(
            map_activity_error(ActivityDbError::PlanBNotFound),
            StatusCode::UNPROCESSABLE_ENTITY
        );
        for error in [
            ActivityDbError::StudentNotFound,
            ActivityDbError::ClassNotFound,
            ActivityDbError::ActivityNotFound,
        ] {
            assert_eq!(map_activity_error(error), StatusCode::NOT_FOUND);
        }
        assert_eq!(
            map_activity_error(ActivityDbError::Database(sqlx::Error::RowNotFound)),
            StatusCode::INTERNAL_SERVER_ERROR
        );
        assert_eq!(
            map_activity_error(ActivityDbError::InvalidDateTime(
                date_time::from_iso("invalida").unwrap_err()
            )),
            StatusCode::INTERNAL_SERVER_ERROR
        );
    }
}
