use anyhow::{Context, Result};
use sqlx::SqlitePool;

use super::dto::NewUserRequest;

pub async fn create_user(pool: &SqlitePool, user_data: NewUserRequest) -> Result<()> {
    // TODO: Revisar el nombre de los campos de Usuario
    sqlx::query("INSERT INTO Usuario (id, foto, usuario, contrasena) VALUES (?,?,?,?)")
        .bind(uuid::Uuid::new_v4().to_string())
        .bind(user_data.foto)
        .bind(user_data.username)
        .bind(user_data.password)
        .execute(pool)
        .await?;
    Ok(())
}
