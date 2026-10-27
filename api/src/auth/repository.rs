//! SQLite user access (the `Usuario` table).

use anyhow::{Context, Result};
use sqlx::SqlitePool;

use super::model::User;

/// Finds a user by username.
pub async fn findByUsername(pool: &SqlitePool, username: &str) -> Result<Option<User>> {
    let row = sqlx::query_as::<_, (i64, String, String)>(
        "SELECT id, Usuario, Contrasena FROM Usuario WHERE Usuario = ?",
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
        "SELECT id, Usuario, Contrasena FROM Usuario WHERE id = ?",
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

/// Comprueba si un usuario pertenece a la tabla `Administrador`.
pub async fn isAdmin(pool: &SqlitePool, userId: i64) -> Result<bool> {
    sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1 FROM Administrador WHERE idTutor = ?
        )",
    )
    .bind(userId)
    .fetch_one(pool)
    .await
    .with_context(|| format!("no se pudo comprobar si el usuario {userId} es administrador"))
}
