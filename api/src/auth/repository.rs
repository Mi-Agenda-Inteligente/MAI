//! Acceso a los usuarios en SQLite (tabla `Tutor`).

use anyhow::{Context, Result};
use sqlx::SqlitePool;

use super::model::User;

/// Busca un usuario por su nombre.
pub async fn find_by_username(pool: &SqlitePool, username: &str) -> Result<Option<User>> {
    let row = sqlx::query_as::<_, (i64, String)>(
        "SELECT idTutor, Contrasena FROM Tutor WHERE Usuario = ?",
    )
    .bind(username)
    .fetch_optional(pool)
    .await
    .with_context(|| format!("no se pudo buscar el usuario {username}"))?;

    Ok(row.map(|(id, password_hash)| User { id, password_hash }))
}
