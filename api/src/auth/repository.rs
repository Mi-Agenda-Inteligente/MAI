//! SQLite user access (the `Tutor` table).

use anyhow::{Context, Result};
use sqlx::SqlitePool;

use super::model::User;

/// Finds a user by username.
pub async fn findByUsername(pool: &SqlitePool, username: &str) -> Result<Option<User>> {
    let row = sqlx::query_as::<_, (i64, String, String)>(
        "SELECT idTutor, Usuario, Contrasena FROM Tutor WHERE Usuario = ?",
    )
    .bind(username)
    .fetch_optional(pool)
    .await
    .with_context(|| format!("no se pudo buscar el usuario {username}"))?;

    Ok(row.map(|(id, username, passwordHash)| User {
        id,
        username,
        passwordHash,
    }))
}

/// Finds a user by ID.
pub async fn findById(pool: &SqlitePool, id: i64) -> Result<Option<User>> {
    let row = sqlx::query_as::<_, (i64, String, String)>(
        "SELECT idTutor, Usuario, Contrasena FROM Tutor WHERE idTutor = ?",
    )
    .bind(id)
    .fetch_optional(pool)
    .await
    .with_context(|| format!("no se pudo buscar el usuario {id}"))?;

    Ok(row.map(|(id, username, passwordHash)| User {
        id,
        username,
        passwordHash,
    }))
}
