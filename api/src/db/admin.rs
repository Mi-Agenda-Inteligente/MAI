use anyhow::Result;
use sqlx::SqlitePool;

pub async fn create_user(
    pool: &SqlitePool,
    username: &str,
    password_hash: &str,
    encrypted_photo: Option<Vec<u8>>,
) -> Result<()> {
    sqlx::query("INSERT INTO Usuario (foto, usuario, contrasena) VALUES (?,?,?)")
        .bind(encrypted_photo)
        .bind(username)
        .bind(password_hash)
        .execute(pool)
        .await?;
    Ok(())
}
