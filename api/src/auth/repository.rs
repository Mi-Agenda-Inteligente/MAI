//! Acceso a los usuarios en SQLite (tabla `Tutor`).

use anyhow::{Context, Result};
use sqlx::SqlitePool;

use super::model::User;

/// Busca un usuario por su nombre.
pub async fn find_by_username(pool: &SqlitePool, username: &str) -> Result<Option<User>> {
    let row = sqlx::query_as::<_, (i64, String, String)>(
        "SELECT idTutor, Usuario, Contrasena FROM Tutor WHERE Usuario = ?",
    )
    .bind(username)
    .fetch_optional(pool)
    .await
    .with_context(|| format!("no se pudo buscar el usuario {username}"))?;

    Ok(row.map(|(id, username, password_hash)| User {
        id,
        username,
        password_hash,
    }))
}

/// Busca un usuario por su identificador.
pub async fn find_by_id(pool: &SqlitePool, id: i64) -> Result<Option<User>> {
    let row = sqlx::query_as::<_, (i64, String, String)>(
        "SELECT idTutor, Usuario, Contrasena FROM Tutor WHERE idTutor = ?",
    )
    .bind(id)
    .fetch_optional(pool)
    .await
    .with_context(|| format!("no se pudo buscar el usuario {id}"))?;

    Ok(row.map(|(id, username, password_hash)| User {
        id,
        username,
        password_hash,
    }))
}
