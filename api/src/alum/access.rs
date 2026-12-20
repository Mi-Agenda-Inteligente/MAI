//! Comprobaciones de acceso compartidas por los handlers del módulo `alum`.

use axum::http::StatusCode;

use crate::{
    AppState,
    auth::{UserRole, access::has_role},
    db::alum::{self, AlumDbError},
};

/// Comprueba que el actor puede acceder a los datos del alumno indicado.
///
/// Pueden acceder el propio alumno, sus tutores y los administradores.
pub(crate) async fn ensure_can_access_student(
    state: &AppState,
    actor_id: &str,
    student_id: &str,
) -> Result<(), StatusCode> {
    let student_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(student_id)
            .fetch_one(&state.pool)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?;
    if !student_exists {
        return Err(StatusCode::NOT_FOUND);
    }
    if actor_id == student_id
        || alum::is_tutor_of(&state.pool, actor_id, student_id)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
        || has_role(state, actor_id, UserRole::Admin).await?
    {
        return Ok(());
    }
    Err(StatusCode::FORBIDDEN)
}

/// Convierte un error de `db::alum` en el código HTTP correspondiente.
pub(crate) fn map_alum_error(error: AlumDbError) -> StatusCode {
    match error {
        AlumDbError::TutorNotFound | AlumDbError::StudentNotFound => StatusCode::NOT_FOUND,
        AlumDbError::Database(_) | AlumDbError::Classes(_) | AlumDbError::UnknownRole { .. } => {
            StatusCode::INTERNAL_SERVER_ERROR
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::classes::ClassDbError;

    #[test]
    fn maps_missing_entities_to_not_found() {
        assert_eq!(
            map_alum_error(AlumDbError::TutorNotFound),
            StatusCode::NOT_FOUND
        );
        assert_eq!(
            map_alum_error(AlumDbError::StudentNotFound),
            StatusCode::NOT_FOUND
        );
    }

    #[test]
    fn maps_internal_errors_to_internal_server_error() {
        assert_eq!(
            map_alum_error(AlumDbError::Database(sqlx::Error::RowNotFound)),
            StatusCode::INTERNAL_SERVER_ERROR
        );
        assert_eq!(
            map_alum_error(AlumDbError::Classes(ClassDbError::NotFound)),
            StatusCode::INTERNAL_SERVER_ERROR
        );
        assert_eq!(
            map_alum_error(AlumDbError::UnknownRole {
                user_id: "u1".to_owned()
            }),
            StatusCode::INTERNAL_SERVER_ERROR
        );
    }
}
