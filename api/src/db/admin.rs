use anyhow::Result;
use sqlx::SqlitePool;
use uuid::Uuid;

pub async fn create_user(
    pool: &SqlitePool,
    username: &str,
    password_hash: &str,
    encrypted_photo: Option<Vec<u8>>,
) -> Result<()> {
    let user_id = Uuid::new_v4().to_string();
    sqlx::query("INSERT INTO Usuario (uuid, foto, Usuario, Contrasena) VALUES (?,?,?,?)")
        .bind(user_id)
        .bind(encrypted_photo)
        .bind(username)
        .bind(password_hash)
        .execute(pool)
        .await?;
    Ok(())
}
